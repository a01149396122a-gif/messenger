#!/usr/bin/env python3
"""قياس سرعة التطبيق على محاكي أندرويد حقيقي.

بيقيس بالأرقام:
- الإقلاع البارد والدافئ (am start -W + سطر Displayed + علامة cold_start من جوه التطبيق)
- فتح محادثة: من الدوسة لحد ما مربع الكتابة يبقى جاهز + علامة chat_open
- السكرول: فريمات Flutter الحقيقية من الـengine ([perf] frames: build/raster/janky)
- الذاكرة: PSS من dumpsys meminfo + RSS من جوه التطبيق، عند 0 / 2 / 10 دقايق
- الصحوات: عدّاد المؤقتات ([perf] wakeups) على القايمة وجوه المحادثة
- حجم الـAPK (لو PERF_APK_BYTES متحدد)

ليه الفريمات من جوه التطبيق؟ Flutter بيرسم على الـGPU من غير ViewRootImpl،
فـ gfxinfo و SurfaceFlinger --latency مش شايفين فريماته. الـengine عنده
build/raster لكل فريم، والتطبيق بيطبعها لما يتبني بـ PERF_TRACE.

كل رقم بيتطبع كسطر PERF واحد، وبيتكتب في perf-artifacts/perf-summary.json.
"""
import json
import os
import re
import statistics
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import android_e2e as E  # noqa: E402

OUT = os.environ.get("PERF_OUT", "perf-artifacts")
os.makedirs(OUT, exist_ok=True)
PKG = E.PKG
ACT = PKG + "/.MainActivity"
LABEL = os.environ.get("PERF_LABEL", "run")
SEED = int(os.environ.get("PERF_SEED", "120"))
RESULTS = {"label": LABEL, "seed_target": SEED}


def log(*a):
    E.log(*a)


def save():
    p = os.path.join(OUT, "perf-summary-%s.json" % LABEL)
    with open(p, "w") as f:
        json.dump(RESULTS, f, indent=2, ensure_ascii=False)
    log("WROTE", p)


def clear_logcat():
    E.shell("logcat -c")


def logcat_text():
    return E.shell("logcat -d -v brief").stdout or ""


# ---------- علامات التطبيق ----------
def perf_marks():
    """علامات [perf] name: Nms اللي التطبيق نفسه بيسجلها (PERF_TRACE)."""
    marks = {}
    for m in re.finditer(r"\[perf\]\s+(\w+):\s*(\d+)ms", logcat_text()):
        marks.setdefault(m.group(1), []).append(int(m.group(2)))
    return marks


def last_marks():
    return {k: v[-1] for k, v in perf_marks().items()}


FRAME_RE = re.compile(
    r"\[perf\] frames win_ms=(\d+) n=(\d+) "
    r"avg_build=([\d.]+) p90_build=([\d.]+) max_build=([\d.]+) "
    r"avg_raster=([\d.]+) p90_raster=([\d.]+) max_raster=([\d.]+) "
    r"janky=(\d+) janky_pct=([\d.]+) total_n=(\d+) total_janky=(\d+)"
)

RSS_RE = re.compile(r"\[perf\] rss kb=(\d+)")

WAKE_RE = re.compile(r"\[perf\] wakeups win=(\d+)s total=(\d+)(.*)")


def frame_lines():
    out = []
    for line in logcat_text().splitlines():
        m = FRAME_RE.search(line)
        if m:
            g = m.groups()
            out.append(
                {
                    "win_ms": int(g[0]),
                    "n": int(g[1]),
                    "avg_build": float(g[2]),
                    "p90_build": float(g[3]),
                    "max_build": float(g[4]),
                    "avg_raster": float(g[5]),
                    "p90_raster": float(g[6]),
                    "max_raster": float(g[7]),
                    "janky": int(g[8]),
                    "janky_pct": float(g[9]),
                    "total_n": int(g[10]),
                    "total_janky": int(g[11]),
                }
            )
    return out


def frame_stats(rows):
    """ملخص من نوافذ التطبيق: متوسط مرجّح بعدد الفريمات، وأسوأ فريم."""
    frames = sum(r["n"] for r in rows)
    if frames == 0:
        return {"frames": 0, "windows": len(rows)}
    def wavg(key):
        return round(sum(r[key] * r["n"] for r in rows) / frames, 2)
    janky = sum(r["janky"] for r in rows)
    return {
        "windows": len(rows),
        "frames": frames,
        "avg_build_ms": wavg("avg_build"),
        "avg_raster_ms": wavg("avg_raster"),
        "p90_build_ms": round(max(r["p90_build"] for r in rows), 2),
        "p90_raster_ms": round(max(r["p90_raster"] for r in rows), 2),
        "worst_build_ms": round(max(r["max_build"] for r in rows), 2),
        "worst_raster_ms": round(max(r["max_raster"] for r in rows), 2),
        "janky_frames": janky,
        "janky_pct": round(100.0 * janky / frames, 1),
        "fps": round(1000.0 * frames / sum(max(r["win_ms"], 1) for r in rows), 1),
    }


def rss_kb():
    vals = [int(m.group(1)) for m in RSS_RE.finditer(logcat_text())]
    return vals[-1] if vals else None


def wakeups():
    """آخر سطر صحوات: الإجمالي + تفصيل كل مؤقت."""
    last = None
    for m in WAKE_RE.finditer(logcat_text()):
        detail = {}
        for part in m.group(3).split():
            if "=" in part:
                k, v = part.split("=", 1)
                try:
                    detail[k] = int(v)
                except ValueError:
                    pass
        last = {"window_s": int(m.group(1)), "total": int(m.group(2)), "by_timer": detail}
    return last


# ---------- الإقلاع ----------
def am_start():
    r = E.shell("am start -W -n " + ACT, timeout=120)
    o = (r.stdout or "") + (r.stderr or "")
    d = {"raw": o.strip()[-400:]}
    for k in ("TotalTime", "WaitTime", "ThisTime"):
        m = re.search(k + r":\s*(\d+)", o)
        d[k.lower()] = int(m.group(1)) if m else None
    return d


def displayed_ms():
    out = E.shell("logcat -d -v brief -s ActivityTaskManager:I").stdout or ""
    best = None
    for line in out.splitlines():
        if "Displayed " + PKG in line:
            m = re.search(r"\+(\d+)s(\d+)ms", line)
            if m:
                best = int(m.group(1)) * 1000 + int(m.group(2))
            else:
                m = re.search(r"\+(\d+)ms", line)
                if m:
                    best = int(m.group(1))
    return best


def stats(values):
    vals = [v for v in values if isinstance(v, int)]
    if not vals:
        return {}
    vals.sort()
    return {"n": len(vals), "median": vals[len(vals) // 2], "min": vals[0], "max": vals[-1]}


def measure_boot():
    log("== cold start")
    cold = []
    disp = []
    for i in range(3):
        E.shell("am force-stop " + PKG)
        time.sleep(4)
        clear_logcat()
        d = am_start()
        time.sleep(2)
        dd = displayed_ms()
        marks = last_marks()
        log("PERF cold_start run=%d total=%s wait=%s displayed=%s marks=%s"
            % (i + 1, d.get("total"), d.get("wait"), dd, marks))
        RESULTS.setdefault("cold_start_am", []).append(
            {"total": d.get("total"), "wait": d.get("wait"), "raw": d.get("raw")}
        )
        if d.get("total") is not None:
            cold.append(d["total"])
        if dd:
            disp.append(dd)
        if "cold_start" in marks:
            RESULTS.setdefault("app_cold_start_ms", []).append(marks["cold_start"])
        time.sleep(3)
    RESULTS["cold_start_total_ms"] = stats(cold)
    RESULTS["cold_start_displayed_ms"] = stats(disp)

    log("== warm start")
    warm = []
    warm_disp = []
    for i in range(3):
        E.shell("input keyevent 3")
        time.sleep(4)
        clear_logcat()
        d = am_start()
        time.sleep(2)
        dd = displayed_ms()
        log("PERF warm_start run=%d total=%s wait=%s displayed=%s"
            % (i + 1, d.get("total"), d.get("wait"), dd))
        if d.get("total") is not None:
            warm.append(d["total"])
        if dd:
            warm_disp.append(dd)
        time.sleep(3)
    RESULTS["warm_start_total_ms"] = stats(warm)
    RESULTS["warm_start_displayed_ms"] = stats(warm_disp)


# ---------- أدوات شاشة ----------
def composer_ready(timeout=25.0):
    """مربع الكتابة ظاهر؟ (حقل EditText جوه المحادثة).

    مش بنستنى نص الـhint: uiautomator مش بيرجّع hint، فكان الفحص بيفشل
    والمحادثة بتفتح سليمة.
    """
    t0 = time.time()
    while time.time() - t0 < timeout:
        if E.edit_fields("composer-chk"):
            return int((time.time() - t0) * 1000)
        time.sleep(0.25)
    return None


def at_chat_list():
    ns = E.nodes(E.ui("cl"))
    for n in ns:
        t = (n["t"] or "") + (n["d"] or "")
        if "دوّر" in t or "إضافة حالة" in t or "محادثة جديدة" in t:
            return True
    return False


def chat_rows():
    ns = E.nodes(E.ui("rows"))
    rows = []
    for n in ns:
        t = (n["t"] or "") + (n["d"] or "")
        if not t:
            continue
        if 400 < n["y"] < 2100:
            rows.append(n)
    return rows


def _login_direct(email, password):
    f = E.edit_fields_wait("login-fields", tries=8)
    RESULTS["login_fields"] = len(f)
    if len(f) < 2:
        E.screencap("login-no-fields")
        return False
    E.tap_xy(f[0]["x"], f[0]["y"], "email")
    E.clear_field()
    E.type_text(email)
    f = E.edit_fields_wait("login-fields2", tries=4) or f
    E.tap_xy(f[1]["x"], f[1]["y"], "password")
    E.clear_field()
    E.type_text(password)
    E.shell("input keyevent 111")
    time.sleep(1)
    if not E.tap("دخول", timeout=12, label="login"):
        E.screencap("login-no-button")
        return False
    time.sleep(8)
    E.dismiss_system_dialogs()
    if E.redeem_invite():
        return True
    if at_chat_list():
        return True
    E.screencap("login-after")
    RESULTS["after_login_text"] = E.summary(E.nodes(E.ui("after-login")))
    return False


# ---------- تجهيز محادثة طويلة ----------
def clear_obstructions():
    """أي نافذة من تطبيق تاني (إعلان Gmail، تحديث نظام) بتغطي التطبيق.

    في run الـbefore ظهرت نافذة «New in Gmail» فوق الشاشة، فخطوة تجهيز
    المحادثة فشلت وكل قياسات المحادثة (فتح/سكرول/إرسال) اتخطّت.
    """
    for label in ("GOT IT", "Got it", "NOT NOW", "Not now", "No thanks",
                  "مش دلوقتي", "OK", "موافق", "السماح", "Allow"):
        for _ in range(2):
            n = E.find(E.nodes(E.ui("obstruction")), label)
            if not n:
                break
            E.shell("input tap %d %d" % (n["x"], n["y"]))
            log("CLEAR", label)
            time.sleep(1.2)


def foreground_pkg():
    """اسم الباكدج اللي واخد الشاشة دلوقتي."""
    out = E.shell("dumpsys activity activities | grep -E 'mResumedActivity|topResumedActivity' | head -3").stdout or ""
    m = re.search(r"u0 ([a-zA-Z0-9_.]+)/", out)
    return m.group(1) if m else ""


def ensure_foreground(tag="fg"):
    """تطبيق تاني (جوجل كالندر مثلاً) بياخد الشاشة وسط القياس.

    حصلت في run حقيقي: بعد الدوس على صف محادثة فتح «Google Calendar» بدل
    التطبيق، فمربع الكتابة مش موجود وكل قياسات المحادثة (فتح/سكرول/إرسال/
    صحوات) اتخطّت. بنتأكد قبل كل قياس إن تطبيقنا هو اللي في المقدمة.
    """
    for _ in range(3):
        p = foreground_pkg()
        if p == PKG:
            return True
        log("FOREIGN_FG", tag, p or "?")
        E.shell("input keyevent 3")
        time.sleep(1.5)
        E.shell("am start -n %s" % ACT)
        time.sleep(4)
        E.dismiss_system_dialogs()
    return foreground_pkg() == PKG


def ensure_thread():
    """محادثة فيها تاريخ طويل: بنبعت [SEED] رسالة بسرعة قبل القياس."""
    ensure_foreground("seed")
    E.back_to_chat_list()
    time.sleep(1.5)
    clear_obstructions()
    rows = chat_rows()
    if not rows:
        log("chat list empty -> creating one with peer")
        E.tap_fab()
        E.tap("محادثة جديدة", timeout=12, label="newchat")
        if E.wait_for("اسم المستخدم", timeout=15):
            E.fill(0, E.PEER_USER)
            E.hide_kb()
            E.tap("افتح", timeout=10, label="open")
            if composer_ready(25) is None:
                log("seed: composer never showed after creating chat")
                return False
    else:
        E.tap_xy(rows[0]["x"], rows[0]["y"], "open-for-seed")
        if composer_ready(25) is None:
            # نافذة من تطبيق تاني أو دوسة ضاعت: ننضّف ونجرب تاني مرة واحدة.
            E.screencap("seed-no-composer")
            RESULTS["seed_fail_text"] = E.summary(E.nodes(E.ui("seed-fail")))
            log("seed: composer never showed, retrying after clearing")
            clear_obstructions()
            E.back_to_chat_list()
            time.sleep(2)
            rows2 = chat_rows()
            if not rows2:
                return False
            E.tap_xy(rows2[0]["x"], rows2[0]["y"], "open-for-seed-2")
            if composer_ready(25) is None:
                log("seed: composer never showed (second try)")
                return False

    f = E.composer_field()
    if not f:
        log("seed: no composer field")
        return False
    w, _ = E.screen_size()
    send_x = w - 60
    send_y = f["y"]
    E.tap_xy(f["x"], f["y"], "composer")
    t0 = time.time()
    for i in range(SEED):
        E.shell("input text 'perf seed %03d'" % i)
        E.shell("input tap %d %d" % (send_x, send_y))
        time.sleep(0.30)
    log("seeded %d messages in %.0fs" % (SEED, time.time() - t0))
    time.sleep(3)
    ns = E.nodes(E.ui("seeded"))
    times = [n for n in ns if re.search(r"\d{1,2}:\d{2}", (n["t"] or "") + (n["d"] or ""))]
    RESULTS["seeded_messages_visible"] = len(times)
    log("visible message rows after seed:", len(times))
    E.screencap("seeded")
    return True


# ---------- فتح محادثة ----------
def measure_chat_open():
    ensure_foreground("chat_open")
    E.back_to_chat_list()
    time.sleep(2)
    clear_obstructions()
    rows = chat_rows()
    if not rows:
        RESULTS["chat_open_ms"] = {"error": "no chat rows"}
        return False
    row = rows[0]
    clear_logcat()
    t0 = time.time()
    E.shell("input tap %d %d" % (row["x"], row["y"]))
    ready = composer_ready(20)
    wall = int((time.time() - t0) * 1000)
    marks = last_marks()
    RESULTS["chat_open_ms"] = {
        "tap_to_composer": ready,
        "wall_total": wall,
        "app_mark_chat_open": marks.get("chat_open"),
        "app_mark_cold_start": marks.get("cold_start"),
    }
    log("PERF chat_open", json.dumps(RESULTS["chat_open_ms"]))
    E.screencap("chat-open")
    return ready is not None


# ---------- السكرول ----------
def measure_scroll(label, rounds=10, idle_after=1.2):
    ensure_foreground(label)
    w, h = E.screen_size()
    clear_logcat()
    t0 = time.time()
    for _ in range(rounds):
        E.shell("input swipe %d %d %d %d 240"
                % (w // 2, int(h * 0.72), w // 2, int(h * 0.28)))
        time.sleep(0.2)
    time.sleep(idle_after)
    rows = frame_lines()
    res = frame_stats(rows)
    res["swipe_seconds"] = round(time.time() - t0, 2)
    RESULTS[label] = res
    log("PERF %s %s" % (label, json.dumps(res)))
    return res


def measure_idle_frames(label="idle_frames", seconds=6):
    clear_logcat()
    time.sleep(seconds)
    rows = frame_lines()
    res = frame_stats(rows)
    res["seconds"] = seconds
    RESULTS[label] = res
    log("PERF %s %s" % (label, json.dumps(res)))


# ---------- الصحوات ----------
def measure_wakeups(label, seconds=65):
    ensure_foreground(label)
    clear_logcat()
    time.sleep(seconds)
    w = wakeups()
    RESULTS[label] = w or {"error": "no wakeup line"}
    log("PERF %s %s" % (label, json.dumps(RESULTS[label])))


# ---------- الذاكرة ----------
def meminfo():
    out = E.shell("dumpsys meminfo " + PKG).stdout or ""
    d = {}
    for key, pat in (
        ("total_pss_kb", r"TOTAL PSS:\s*(\d+)"),
        ("total_rss_kb", r"TOTAL RSS:\s*(\d+)"),
        ("java_heap_kb", r"Java Heap:\s*(\d+)"),
        ("native_heap_kb", r"Native Heap:\s*(\d+)"),
        ("graphics_kb", r"Graphics:\s*(\d+)"),
        ("activities", r"Activities:\s*(\d+)"),
        ("views", r"Views:\s*(\d+)"),
    ):
        m = re.search(pat, out)
        if m:
            d[key] = int(m.group(1))
    if "total_pss_kb" not in d:
        m = re.search(r"^\s*TOTAL\s+(\d+)", out, re.M)
        if m:
            d["total_pss_kb"] = int(m.group(1))
    d["app_rss_kb"] = rss_kb()
    return d


def sample_memory(tag):
    d = meminfo()
    RESULTS.setdefault("memory_samples", {})[tag] = d
    log("PERF memory %s %s" % (tag, json.dumps(d)))
    return d


def usage_loop(seconds):
    """استخدام حقيقي مصغّر: فتح/قفل محادثة، سكرول، رجوع للقايمة، بحث."""
    w, h = E.screen_size()
    end = time.time() + seconds
    i = 0
    while time.time() < end:
        i += 1
        rows = chat_rows()
        if rows:
            E.shell("input tap %d %d" % (rows[0]["x"], rows[0]["y"]))
            time.sleep(2)
            for _ in range(3):
                E.shell("input swipe %d %d %d %d 200"
                        % (w // 2, int(h * 0.7), w // 2, int(h * 0.35)))
                time.sleep(0.2)
            E.shell("input keyevent 4")
            time.sleep(1.5)
        log("usage loop %d" % i)


# ---------- الإرسال ----------
def measure_send():
    ensure_foreground("send")
    f = E.composer_field()
    if not f:
        RESULTS["send_ms"] = {"error": "no composer"}
        return
    text = "perf send %d" % int(time.time() % 100000)
    E.tap_xy(f["x"], f["y"], "composer")
    E.type_text(text)
    E.hide_kb()
    clear_logcat()
    t0 = time.time()
    E.tap_send()
    ms = None
    while time.time() - t0 < 25:
        ns = E.nodes(E.ui("sent"))
        if any(text in ((n["t"] or "") + (n["d"] or "")) for n in ns):
            ms = int((time.time() - t0) * 1000)
            break
        time.sleep(0.3)
    marks = last_marks()
    RESULTS["send_ms"] = {
        "tap_to_visible": ms,
        "app_mark_send_ack": marks.get("send_ack"),
    }
    log("PERF send", json.dumps(RESULTS["send_ms"]))


def quiet_system():
    """نسكّت النظام قبل أي قياس.

    إعلانات جوجل (زي «New in Gmail») كانت بتظهر فوق التطبيق أثناء القياس،
    فخطوة تجهيز المحادثة تفشل وكل قياسات المحادثة تتخطى. تعطيل التطبيقات
    اللي بتعمل الإعلانات + وضع عدم الإزعاج بيخلي الجلسة نظيفة ومتكررة.
    """
    for pkg in ("com.google.android.gm", "com.google.android.apps.photos",
                "com.google.android.youtube", "com.android.vending",
                "com.google.android.apps.maps", "com.google.android.calendar",
                "com.google.android.apps.docs", "com.google.android.apps.messaging",
                "com.google.android.googlequicksearchbox",
                "com.google.android.apps.youtube.music", "com.google.android.videos",
                "com.google.android.apps.tachyon", "com.google.android.apps.wellbeing"):
        E.shell("pm disable-user --user 0 %s" % pkg)
    E.shell("settings put global heads_up_notifications_enabled 0")
    E.shell("cmd notification set_dnd on")
    E.shell("settings put secure show_ime_with_hard_keyboard 0")
    log("system quieted")


def main():
    log("=== PERF start", time.strftime("%F %T"), "label", LABEL)
    E.adb("wait-for-device", timeout=300)
    for _ in range(90):
        if "1" in (E.shell("getprop sys.boot_completed").stdout or ""):
            break
        time.sleep(4)
    E.shell("wm dismiss-keyguard")
    E.shell("input keyevent 82")
    E.shell("pm grant %s android.permission.POST_NOTIFICATIONS" % PKG)
    quiet_system()
    RESULTS["screen"] = list(E.screen_size())
    apk = os.environ.get("PERF_APK_BYTES")
    if apk:
        try:
            RESULTS["apk_bytes"] = int(apk)
        except ValueError:
            pass

    measure_boot()

    E.shell("monkey -p %s -c android.intent.category.LAUNCHER 1" % PKG)
    time.sleep(6)
    E.dismiss_system_dialogs()
    logged = False
    if E.wait_for("الإيميل", timeout=40, tag="signin"):
        E.screencap("signin")
        fields = E.edit_fields_wait("signin-fields", tries=6)
        RESULTS["signin_fields"] = len(fields)
        if len(fields) >= 4:
            E.tap("عندي حساب", timeout=6, label="to-signin")
            time.sleep(2)
        logged = _login_direct(E.EMAIL, E.PASSWORD)
        if not logged:
            logged = E.login_or_signup(E.EMAIL, E.PASSWORD, E.ME_USER, E.ME_NAME, "perf")
    else:
        logged = at_chat_list()
        RESULTS["login_screen_missing"] = True
    if not logged and at_chat_list():
        logged = True
    RESULTS["logged_in"] = bool(logged)
    log("logged_in", logged)
    if not logged:
        save()
        return

    clear_logcat()
    time.sleep(3)
    E.screencap("chat-list")
    RESULTS["chat_rows_on_list"] = len(chat_rows())

    # ١) القايمة: سكرول + فريمات خاملة + صحوات
    measure_scroll("list_scroll")
    measure_idle_frames("list_idle_frames", seconds=6)
    measure_wakeups("wakeups_list", seconds=65)
    sample_memory("list_t0")

    # ٢) محادثة طويلة
    if ensure_thread():
        E.back_to_chat_list()
        time.sleep(2)
        if measure_chat_open():
            measure_scroll("chat_scroll")
            measure_idle_frames("chat_idle_frames", seconds=6)
            measure_wakeups("wakeups_chat", seconds=65)
            measure_send()

    # ٣) الذاكرة مع الاستخدام
    sample_memory("after_chat")
    usage_loop(100)
    sample_memory("after_2min")
    usage_loop(420)
    sample_memory("after_10min")

    marks = last_marks()
    RESULTS["final_marks"] = marks
    log("PERF final marks", marks)
    save()
    log("=== PERF end")
    log("PERF SUMMARY " + json.dumps(RESULTS, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # noqa: BLE001
        RESULTS["error"] = str(e)
        save()
        log("PERF ERROR", e)
        raise
