#!/usr/bin/env python3
"""قياس سرعة التطبيق على محاكي أندرويد حقيقي.

بيقيس بالأرقام:
- الإقلاع البارد والدافئ (am start -W + سطر Displayed + علامات [perf] من جوه التطبيق)
- تحميل قائمة المحادثات
- فتح محادثة فيها تاريخ طويل
- إرسال رسالة (من الدوسة لحد ما الرسالة تبان، ومنها لحد تأكيد السيرفر)
- السكرول: معدل الإطارات والإطارات اللي فاتت الـvsync (SurfaceFlinger --latency)
- الذاكرة بعد دقايق استخدام (dumpsys meminfo)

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
RESULTS = {"label": LABEL}


def log(*a):
    E.log(*a)


def save():
    p = os.path.join(OUT, "perf-summary-%s.json" % LABEL)
    with open(p, "w") as f:
        json.dump(RESULTS, f, indent=2, ensure_ascii=False)
    log("WROTE", p)


def clear_logcat():
    E.shell("logcat -c")


def perf_marks():
    """علامات [perf] اللي التطبيق نفسه بيسجلها في logcat (PERF_TRACE)."""
    out = E.shell("logcat -d -v brief").stdout or ""
    marks = {}
    for m in re.finditer(r"\[perf\]\s+(\w+):\s*(\d+)ms", out):
        marks.setdefault(m.group(1), []).append(int(m.group(2)))
    return marks


def last_marks():
    m = perf_marks()
    return {k: v[-1] for k, v in m.items()}


def displayed_ms():
    """سطر ActivityTaskManager: Displayed ... +1s234ms."""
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


def am_start():
    r = E.shell("am start -W -n " + ACT, timeout=120)
    o = (r.stdout or "") + (r.stderr or "")
    d = {}
    for k in ("TotalTime", "WaitTime", "ThisTime"):
        m = re.search(k + r":\s*(\d+)", o)
        d[k.lower()] = int(m.group(1)) if m else None
    return d


def stats(values):
    vals = [v for v in values if isinstance(v, int)]
    if not vals:
        return {}
    vals.sort()
    return {
        "n": len(vals),
        "median": vals[len(vals) // 2],
        "min": vals[0],
        "max": vals[-1],
    }


# ---------- الإقلاع ----------
def measure_boot():
    log("== cold start")
    cold = []
    cold_disp = []
    for i in range(3):
        E.shell("am force-stop " + PKG)
        time.sleep(4)
        clear_logcat()
        d = am_start()
        time.sleep(2)
        disp = displayed_ms()
        marks = last_marks()
        log("PERF cold_start run=%d total=%s wait=%s displayed=%s marks=%s"
            % (i + 1, d.get("total"), d.get("wait"), disp, marks))
        if d.get("total") is not None:
            cold.append(d["total"])
        if disp:
            cold_disp.append(disp)
        if "cold_start" in marks:
            RESULTS.setdefault("app_cold_start_ms", []).append(marks["cold_start"])
        time.sleep(3)
    RESULTS["cold_start_total_ms"] = stats(cold)
    RESULTS["cold_start_displayed_ms"] = stats(cold_disp)

    log("== warm start")
    warm = []
    for i in range(3):
        E.shell("input keyevent 3")
        time.sleep(4)
        d = am_start()
        log("PERF warm_start run=%d total=%s wait=%s" % (i + 1, d.get("total"), d.get("wait")))
        if d.get("total") is not None:
            warm.append(d["total"])
        time.sleep(3)
    RESULTS["warm_start_total_ms"] = stats(warm)


# ---------- أدوات شاشة ----------
def ui_dump_ms():
    t0 = time.time()
    ns = E.nodes(E.ui("poll"))
    return ns, int((time.time() - t0) * 1000)


def wait_visible(needle, timeout=20.0):
    """من لحظة النداء لحد أول dump فيه النص. بيرجّع (ms, dump_ms) أو (None, dump_ms)."""
    t0 = time.time()
    last_dump = 0
    while time.time() - t0 < timeout:
        ns, dump_ms = ui_dump_ms()
        last_dump = dump_ms
        if E.find(ns, needle):
            return int((time.time() - t0) * 1000), last_dump
    return None, last_dump


# ---------- السكرول ----------
def sf_layer():
    out = E.shell("dumpsys SurfaceFlinger --list").stdout or ""
    cands = [l.strip() for l in out.splitlines() if "messenger" in l.lower()]
    for c in cands:
        if "SurfaceView" in c:
            return c
    return cands[0] if cands else None


def sf_frames(layer):
    out = E.shell("dumpsys SurfaceFlinger --latency '%s'" % layer).stdout or ""
    lines = [l for l in out.splitlines() if l.strip()]
    if not lines:
        return 0, []
    period = int(lines[0].strip()) if lines[0].strip().isdigit() else 0
    frames = []
    for l in lines[1:]:
        p = l.split()
        if len(p) >= 3:
            try:
                d, a, r = int(p[0]), int(p[1]), int(p[2])
            except ValueError:
                continue
            if a > 0:
                frames.append(a)
    return period, sorted(frames)


def measure_scroll(rounds=8):
    layer = sf_layer()
    log("SF layer:", layer)
    if not layer:
        RESULTS["scroll"] = {"error": "no layer"}
        return
    period, before = sf_frames(layer)
    RESULTS["scroll_refresh_ms"] = round(period / 1e6, 2) if period else None
    w, h = E.screen_size()
    t0 = time.time()
    for _ in range(rounds):
        E.shell("input swipe %d %d %d %d 220" % (w // 2, int(h * 0.75), w // 2, int(h * 0.30)))
        time.sleep(0.15)
    time.sleep(0.6)
    period2, after = sf_frames(layer)
    last_before = before[-1] if before else 0
    new = [a for a in after if a > last_before]
    if len(new) < 2:
        RESULTS["scroll"] = {"error": "no frames captured", "frames": len(new)}
        return
    gaps = [(new[i + 1] - new[i]) / 1e6 for i in range(len(new) - 1)]
    duration_ms = (new[-1] - new[0]) / 1e6
    refresh = period2 / 1e6 if period2 else 16.7
    janky = [g for g in gaps if g > refresh * 1.5]
    RESULTS["scroll"] = {
        "swipe_seconds": round(time.time() - t0, 2),
        "frames": len(new),
        "duration_ms": round(duration_ms),
        "fps": round(len(new) / (duration_ms / 1000.0), 1) if duration_ms else None,
        "median_frame_ms": round(statistics.median(gaps), 1),
        "p90_frame_ms": round(sorted(gaps)[int(len(gaps) * 0.9)], 1),
        "worst_frame_ms": round(max(gaps), 1),
        "janky_frames": len(janky),
        "janky_pct": round(100.0 * len(janky) / len(gaps), 1),
        "refresh_ms": round(refresh, 2),
    }
    log("PERF scroll", json.dumps(RESULTS["scroll"]))


# ---------- الذاكرة ----------
def measure_memory():
    out = E.shell("dumpsys meminfo " + PKG).stdout or ""
    d = {}
    m = re.search(r"TOTAL PSS:\s*(\d+)", out)
    if m:
        d["total_pss_kb"] = int(m.group(1))
    m = re.search(r"TOTAL RSS:\s*(\d+)", out)
    if m:
        d["total_rss_kb"] = int(m.group(1))
    if "total_pss_kb" not in d:
        m = re.search(r"^\s*TOTAL\s+(\d+)", out, re.M)
        if m:
            d["total_pss_kb"] = int(m.group(1))
    for key, pat in (
        ("java_heap_kb", r"Java Heap:\s*(\d+)"),
        ("native_heap_kb", r"Native Heap:\s*(\d+)"),
        ("graphics_kb", r"Graphics:\s*(\d+)"),
    ):
        m = re.search(pat, out)
        if m:
            d[key] = int(m.group(1))
    RESULTS["memory"] = d
    log("PERF memory", json.dumps(d))
    with open(os.path.join(OUT, "meminfo-%s.txt" % LABEL), "w") as f:
        f.write(out)


# ---------- استهلاك الشبكة (ميجابايت لكل جلسة) ----------
def app_uid():
    out = E.shell("dumpsys package " + PKG).stdout or ""
    m = re.search(r"userId=(\d+)", out)
    return m.group(1) if m else None


def net_bytes():
    """إجمالي البايت اللي التطبيق استقبلها/بعتها من أول ما الجهاز قام."""
    uid = app_uid()
    if not uid:
        return {"uid": None, "rx": 0, "tx": 0}
    out = E.shell("dumpsys netstats detail").stdout or ""
    rx = tx = 0
    for line in out.splitlines():
        if ("uid=%s" % uid) not in line:
            continue
        for m in re.finditer(r"(?:rb|rxBytes)=(\d+)", line):
            rx += int(m.group(1))
        for m in re.finditer(r"(?:tb|txBytes)=(\d+)", line):
            tx += int(m.group(1))
    return {"uid": uid, "rx": rx, "tx": tx}


def net_mark(name, before):
    now = net_bytes()
    delta = {
        "rx_kb": round((now["rx"] - before["rx"]) / 1024.0, 1),
        "tx_kb": round((now["tx"] - before["tx"]) / 1024.0, 1),
    }
    RESULTS.setdefault("net_kb", {})[name] = delta
    log("PERF net %s %s" % (name, json.dumps(delta)))
    return now


# ---------- السيناريو ----------
def _at_chat_list():
    """القائمة ظاهرة؟ (البحث اسمه «دوّر» مش «دوّر على محادثة»)."""
    ns = E.nodes(E.ui("cl"))
    for n in ns:
        t = (n["t"] or "") + (n["d"] or "")
        if "دوّر" in t or "إضافة حالة" in t or "محادثة جديدة" in t:
            return True
    return False


def _login_direct(email, password):
    """دخول من غير أي BACK: ESC يقفل الكيبورد، وبعدها دوسة على «دخول»."""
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
    if _at_chat_list():
        return True
    E.screencap("login-after")
    RESULTS["after_login_text"] = E.summary(E.nodes(E.ui("after-login")))
    return False


def ensure_thread(target=80):
    """محادثة فيها تاريخ طويل: بنبعت [target] رسالة بسرعة قبل القياس.

    السرعة هنا مقصودة: كل رسالة = كتابة + دوسة إرسال من غير أي انتظار
    زايد، عشان التجهيز ما ياخدش دقايق.
    """
    E.back_to_chat_list()
    time.sleep(1.5)
    ns = E.nodes(E.ui("seed-list"))
    rows = [n for n in ns if (n["t"] or n["d"]) and 300 < n["y"] < 2000]
    if not rows:
        log("chat list empty -> creating one with peer")
        E.tap_fab()
        E.tap("محادثة جديدة", timeout=12, label="newchat")
        if E.wait_for("اسم المستخدم", timeout=15):
            E.fill(0, E.PEER_USER)
            E.hide_kb()
            E.tap_start_chat(label="open")
            E.wait_for("اكتب رسالة", timeout=25)
    else:
        E.tap_xy(rows[0]["x"], rows[0]["y"], "open-for-seed")
        E.wait_for("اكتب رسالة", timeout=25)

    f = E.composer_field()
    if not f:
        log("seed: no composer")
        return False
    w, _ = E.screen_size()
    send_x = w - 60
    send_y = f["y"]
    E.tap_xy(f["x"], f["y"], "composer")
    t0 = time.time()
    for i in range(target):
        E.shell("input text 'perf seed %03d'" % i)
        E.shell("input tap %d %d" % (send_x, send_y))
        time.sleep(0.35)
    log("seeded %d messages in %.0fs" % (target, time.time() - t0))
    time.sleep(3)
    # عدد الرسايل الظاهرة (نص فيه وقت HH:MM) — للتأكد إن التاريخ اتبنى فعلًا
    ns = E.nodes(E.ui("seeded"))
    times = [n for n in ns if re.search(r"\d{1,2}:\d{2}", (n["t"] or "") + (n["d"] or ""))]
    RESULTS["seeded_messages_visible"] = len(times)
    log("visible message rows after seed:", len(times))
    E.screencap("seeded")
    return True


def measure_chat_open():
    E.back_to_chat_list()
    time.sleep(2)
    ns = E.nodes(E.ui("list"))
    rows = [n for n in ns if (n["t"] or n["d"]) and 300 < n["y"] < 2000]
    if not rows:
        RESULTS["chat_open_ms"] = {"error": "no chat rows"}
        return False
    row = rows[0]
    clear_logcat()
    t0 = time.time()
    E.shell("input tap %d %d" % (row["x"], row["y"]))
    ms, dump_ms = wait_visible("اكتب رسالة", timeout=20)
    wall = int((time.time() - t0) * 1000)
    marks = last_marks()
    RESULTS["chat_open_ms"] = {
        "tap_to_visible": ms,
        "wall_total": wall,
        "dump_overhead_ms": dump_ms,
        "app_mark_chat_open": marks.get("chat_open"),
    }
    log("PERF chat_open", json.dumps(RESULTS["chat_open_ms"]))
    E.screencap("chat-open")
    return ms is not None


def measure_send():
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
    ms, dump_ms = wait_visible(text, timeout=25)
    marks = last_marks()
    RESULTS["send_ms"] = {
        "tap_to_visible": ms,
        "dump_overhead_ms": dump_ms,
        "app_mark_send_ack": marks.get("send_ack"),
    }
    log("PERF send", json.dumps(RESULTS["send_ms"]))


def _launch_app(tries=3):
    """بيفتح التطبيق ويتأكد إن العملية شغالة. False لو ما فتحش خالص."""
    for i in range(tries):
        E.shell("monkey -p %s -c android.intent.category.LAUNCHER 1" % PKG)
        time.sleep(5)
        pid = (E.shell("pidof %s" % PKG).stdout or "").strip()
        if pid:
            log("app pid", pid, "after try", i + 1)
            return True
        log("app not running after monkey try", i + 1, "— am start")
        E.shell("am start -n %s" % ACT)
        time.sleep(6)
        pid = (E.shell("pidof %s" % PKG).stdout or "").strip()
        if pid:
            log("app pid", pid, "after am start try", i + 1)
            return True
    return False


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
    RESULTS["screen"] = list(E.screen_size())

    measure_boot()

    # الدخول
    # التطبيق لازم يكون فاتح فعلًا قبل أي قياس. `monkey` بيفشل بصمت ويسيب
    # اللانشر (شوفناه في رن ٣٠ ديسمبر: الشاشة كانت Gmail/Photos/YouTube
    # والرن قال success) — فبنتأكد من pid ونعيد المحاولة بـ`am start`، ولو
    # لسه مقفول بنفشل بدل ما نقيس صفر.
    launched = _launch_app()
    RESULTS["launch_ok"] = launched
    if not launched:
        log("PERF ERROR: التطبيق ما فتحش — القياس ملوش معنى")
        save()
        sys.exit(3)
    time.sleep(6)
    E.dismiss_system_dialogs()
    logged = False
    # شاشة الدخول والتسجيل في نفس الملف: لو ظهر ٤ حقول يبقى إحنا على
    # التسجيل (اسم، اسم مستخدم، إيميل، باسورد) — والحساب موجود أصلًا،
    # فبنسجّل الدخول بحقلين بس بعد ما نرجع لشاشة الدخول.
    if E.wait_for("الإيميل", timeout=40, tag="signin"):
        E.screencap("signin")
        fields = E.edit_fields_wait("signin-fields", tries=6)
        RESULTS["signin_fields"] = len(fields)
        if len(fields) >= 4:
            # على شاشة التسجيل: نضغط "معنديش حساب" لو موجودة، وإلا نكمّل
            # بالتسجيل مباشرة (الحساب موجود فبيرجع لشاشة الدخول).
            E.tap("عندي حساب", timeout=6, label="to-signin")
            time.sleep(2)
            fields = E.edit_fields_wait("signin-fields2", tries=6)
            RESULTS["signin_fields_after_toggle"] = len(fields)
        # الدخول بضغطات مباشرة بدل login_or_signup: دالة hide_kb جوه
        # login_or_signup بتدوس BACK، وBACK على شاشة الدخول بيقفل التطبيق
        # ويرجّع اللانشر (شوفناه في اللوج). ESC (111) بيقفل الكيبورد بس.
        logged = _login_direct(E.EMAIL, E.PASSWORD)
        if not logged:
            logged = E.login_or_signup(E.EMAIL, E.PASSWORD, E.ME_USER, E.ME_NAME, "perf")
        if not logged:
            E.screencap("login-failed")
            RESULTS["login_screen_text"] = E.summary(E.nodes(E.ui("login-fail")))
    else:
        logged = _at_chat_list()
        RESULTS["login_screen_missing"] = True
    if not logged and _at_chat_list():
        logged = True
    RESULTS["logged_in"] = bool(logged)
    log("logged_in", logged)
    if logged:
        clear_logcat()
        time.sleep(3)
        marks = last_marks()
        RESULTS["chat_list_marks"] = marks
        log("PERF chat_list marks", marks)

        E.screencap("chat-list")
        ensure_thread()
        E.back_to_chat_list()
        time.sleep(2)
        net = net_bytes()
        RESULTS["net_start"] = net
        measure_chat_open()
        net = net_mark("open_chat", net)
        measure_scroll()
        net = net_mark("scroll", net)
        measure_send()
        net = net_mark("send", net)
        # استخدام شوية قبل قياس الذاكرة
        time.sleep(20)
        E.back_to_chat_list()
        time.sleep(5)
        net_mark("back_to_list", net)
        measure_memory()
        marks = last_marks()
        RESULTS["final_marks"] = marks
        log("PERF final marks", marks)

    save()
    log("=== PERF end")
    log("PERF SUMMARY " + json.dumps(RESULTS, ensure_ascii=False))

    # بوابة: رن من غير دخول أو من غير أرقام إقلاع = فشل صريح.
    # الهارنس ده كان بيعلن نجاح وهو راجع {} وlogged_in=false، وده أسوأ من
    # مفيش هارنس: بيخلّي رقم مش موجود يبان مقيس.
    missing = []
    if not RESULTS.get("logged_in"):
        missing.append("logged_in=false")
    if not RESULTS.get("cold_start_total_ms"):
        missing.append("cold_start_total_ms={}")
    if missing:
        log("PERF FAIL: " + " · ".join(missing))
        sys.exit(2)


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # noqa: BLE001
        RESULTS["error"] = str(e)
        save()
        log("PERF ERROR", e)
        raise
