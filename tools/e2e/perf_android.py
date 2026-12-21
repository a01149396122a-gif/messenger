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
    # اللقطات بتتحفظ في e2e-artifacts ومش بتترفع مع الـperf-artifacts،
    # فبننسخها هنا عشان تبقى مع نتيجة القياس ونشوف الشاشة اللي اتقاست.
    try:
        import glob
        import shutil
        for shot in glob.glob(os.path.join("e2e-artifacts", "*.png")):
            shutil.copy(shot, os.path.join(OUT, os.path.basename(shot)))
    except Exception as exc:  # noqa: BLE001
        log("copy screenshots failed:", exc)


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


def gfx_raw():
    """نص dumpsys gfxinfo كامل (بنحتفظ بأوله للتشخيص)."""
    r = E.shell("dumpsys gfxinfo " + PKG, timeout=120)
    return (r.stdout or "") + (r.stderr or "")


def gfx_stats(tag):
    """عدادات gfxinfo: إجمالي الفريمات، الـjanky، والنسب المئوية.

    بيعيد المحاولة ٤ مرات: على محاكي مشغول الأمر بيرجع فاضي أحيانًا
    (شفنا "no frames captured" في رن كامل)، والمحاولة التانية بتنجح.
    """
    for attempt in range(4):
        out = gfx_raw()
        total = janky = None
        m = re.search(r"Total frames rendered:\s*(\d+)", out)
        if m:
            total = int(m.group(1))
        m = re.search(r"Janky frames:\s*(\d+)", out)
        if m:
            janky = int(m.group(1))
        if total is not None:
            pcts = {}
            for p in ("50th", "90th", "95th", "99th"):
                m = re.search(p + r" percentile:\s*(\d+)ms", out)
                if m:
                    pcts[p] = int(m.group(1))
            return {
                "total": total,
                "janky": janky,
                "percentiles_ms": pcts,
                "head": [l.strip() for l in out.splitlines()[:6] if l.strip()],
            }
        RESULTS.setdefault("gfx_debug", {})["%s_attempt%d" % (tag, attempt)] = {
            "len": len(out),
            "head": [l.strip() for l in out.splitlines()[:6] if l.strip()],
        }
        log("gfxinfo read %s attempt %d empty (len=%d)" % (tag, attempt, len(out)))
        time.sleep(1.5)
    return None


def open_first_chat():
    """بنفتح أول محادثة (الثريد اللي اتزرع فيه ١٢٠ رسالة) للسكرول."""
    if E.composer_field() is not None:
        return True
    goto_chat_list()
    ns = E.nodes(E.ui("open-chat"))
    rows = chat_rows(ns)
    if not rows:
        return False
    E.shell("input tap %d %d" % (rows[0]["x"], rows[0]["y"]))
    time.sleep(2.5)
    return E.composer_field() is not None


def measure_scroll(rounds=8):
    """سكرول الثريد الطويل، والـjank من gfxinfo.

    الطريقة: reset للعدادات قبل السحب، وبعد السحب بنقرا من غير أي reset في
    النص — فالعدادات اللي بتطلع هي اللي اترسم في السحب بالظبط، مش تراكمي
    من أول ما التطبيق قام.
    """
    ensure_foreground()
    # السكرول جوه الثريد الطويل (١٢٠ رسالة): القايمة عندها ٩ صفوف بس
    # فالسحب فيها مش بيولّد فريمات كفاية، والثريد هو اللي المستخدم بيحسه.
    RESULTS["scroll_in_thread"] = open_first_chat()
    time.sleep(1.0)
    w, h = E.screen_size()
    # reset بيقتل العدادات على المحاكي ده: بعد reset، "Total frames rendered"
    # فضل صفر والنسب المئوية فضلت 4950ms طول الجلسة (اتأكد في رن
    # delta2-offline: gfx_before.total=0 وgfx_after.total=0 بعد سحب كامل).
    # فالطريقة الشغالة الوحيدة هي الفرق التراكمي: قراءة قبل السحب وقراءة
    # بعده، والفرق هو اللي اترسم في النافذة.
    RESULTS["gfx_method"] = "cumulative-delta"
    before = gfx_stats("before")
    RESULTS["gfx_before_reset"] = before
    t0 = time.time()
    for _ in range(rounds):
        E.shell("input swipe %d %d %d %d 220" % (w // 2, int(h * 0.75), w // 2, int(h * 0.30)))
        time.sleep(0.15)
    time.sleep(0.6)
    elapsed = time.time() - t0
    after = gfx_stats("after")
    RESULTS["gfx_after"] = after
    if after and before:
        base_total = before.get("total") or 0
        base_janky = before.get("janky") or 0
        frames = after["total"] - base_total
        janky = (after["janky"] or 0) - base_janky
        if frames > 0:
            RESULTS["scroll"] = {
                "source": "gfxinfo-cumulative-delta",
                "frames": frames,
                "seconds": round(elapsed, 2),
                "fps": round(frames / elapsed, 1) if elapsed else None,
                "janky_frames": janky,
                "janky_pct": round(100.0 * janky / frames, 1) if frames else None,
                "percentiles_ms": after.get("percentiles_ms"),
            }
            log("PERF scroll", json.dumps(RESULTS["scroll"]))
            return

    # احتياطي: SurfaceFlinger (لو gfxinfo مطلعش أرقام)
    layer = sf_layer()
    log("scroll fallback SF layer:", layer)
    if not layer:
        RESULTS["scroll"] = {"error": "no gfxinfo counters and no SF layer"}
        return
    period, before = sf_frames(layer)
    new = [a for a in before if a > 0]
    if len(new) < 2:
        RESULTS["scroll"] = {"error": "no frames captured"}
        return
    gaps = [(new[i + 1] - new[i]) / 1e6 for i in range(len(new) - 1)]
    duration_ms = (new[-1] - new[0]) / 1e6
    refresh = (period / 1e6) if period else 16.7
    janky = [g for g in gaps if g > refresh * 1.5]
    RESULTS["scroll"] = {
        "source": "surfaceflinger",
        "frames": len(new),
        "fps": round(len(new) / (duration_ms / 1000.0), 1) if duration_ms else None,
        "median_frame_ms": round(statistics.median(gaps), 1),
        "p90_frame_ms": round(sorted(gaps)[int(len(gaps) * 0.9)], 1),
        "worst_frame_ms": round(max(gaps), 1),
        "janky_frames": len(janky),
        "janky_pct": round(100.0 * len(janky) / len(gaps), 1),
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
    # ESC مش آمن على أندرويد 13+: التطبيق بيعمل BackInvokedCallback فالحتة
    # دي بتتقري كـ«رجوع» وتقفل الشاشة (اتأكد من logcat: التطبيق بيروح للهوم
    # بعد كتابة الباسورد من غير أي كراش). hide_kb بتبعت BACK بس لو
    # الكيبورد مفتوح فعلاً، وبعدها بنتأكد إن التطبيق لسه في المقدمة.
    E.hide_kb()
    time.sleep(0.5)
    focus = E.shell("dumpsys window | grep -i mCurrentFocus").stdout or ""
    if E.PKG not in focus:
        log("login: app left foreground after hide_kb ->", focus.strip()[:120])
        E.shell("am start -n " + ACT)
        time.sleep(1.5)
    # «دخول» موجودة مرتين على الشاشة: تاب فوق (دخول/إنشاء حساب) وزرار
    # الإرسال تحت. find بيرجّع أول واحدة = التاب، فالدوسة مكانها صح ومفيش
    # تسجيل دخول (اتأكد من after_login_text: الشاشة فاضلة زي ما هي).
    # بنختار آخر «دخول» في الشجرة = الزرار.
    tapped = False
    for _ in range(6):
        ns = E.nodes(E.ui("login-buttons"))
        hits = [n for n in ns if n["t"] == "دخول" or n["d"] == "دخول"]
        if hits:
            btn = hits[-1]
            E.tap_xy(btn["x"], btn["y"], "login-submit")
            tapped = True
            break
        time.sleep(1.0)
    if not tapped and not E.tap("دخول", timeout=12, label="login"):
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
    dump_crash_log("login")
    resumed = E.shell("dumpsys activity activities | grep -i mResumedActivity").stdout or ""
    RESULTS["resumed_after_login"] = resumed.strip()[:200]
    return False


def ensure_thread(target=80):
    """محادثة فيها تاريخ طويل: بنبعت [target] رسالة بسرعة قبل القياس.

    السرعة هنا مقصودة: كل رسالة = كتابة + دوسة إرسال من غير أي انتظار
    زايد، عشان التجهيز ما ياخدش دقايق.
    """
    goto_chat_list()
    time.sleep(1.5)
    ns = E.nodes(E.ui("seed-list"))
    rows = chat_rows(ns)
    if not rows:
        log("chat list empty -> creating one with peer")
        E.tap_fab()
        E.tap("محادثة جديدة", timeout=12, label="newchat")
        if E.wait_for("اسم المستخدم", timeout=15):
            E.fill(0, E.PEER_USER)
            E.hide_kb()
            E.tap("افتح", timeout=10, label="open")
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


def ensure_foreground():
    """التطبيق لازم يكون في المقدمة قبل أي قياس.

    على images جوجل، تطبيقات زي Calendar بتطلع شاشة ترحيب أول تشغيل وبتاخد
    الفوكس، فالدوسات بتروح لها والقياس كله بيرجع أخطاء (no composer /
    no layer). بنتأكد من mCurrentFocus ونرجّع التطبيق للمقدمة.
    """
    for _ in range(3):
        E.shell("am start -n " + ACT)
        time.sleep(1.2)
        out = E.shell("dumpsys window | grep -i mCurrentFocus").stdout or ""
        if PKG in out:
            return True
        log("foreground:", out.strip()[:120])
    RESULTS["foreground_failed"] = True
    resumed = E.shell("dumpsys activity activities | grep -i mResumedActivity").stdout or ""
    RESULTS["resumed_activity"] = resumed.strip()[:200]
    tail = E.shell("logcat -d -t 200").stdout or ""
    lines = [l for l in tail.splitlines() if E.PKG in l or "FATAL" in l or "AndroidRuntime" in l]
    RESULTS["logcat_tail"] = lines[-25:]
    return False


def quiet_google_apps():
    """بيعطّل تطبيقات جوجل اللي بتاخد الفوكس أول تشغيل (Calendar وأخواته).

    force-stop مش كفاية: Calendar بيرجع يفتح شاشة الترحيب وياخد الفوكس
    تاني وسط القياس (اتأكد من اللقطات). disable-user بيمنعه من الرجوع
    خالص على المحاكي، والجهاز بيتعمل له wipe بعد كل run.
    """
    # Calendar بيرجع يفتح شاشة الترحيب وياخد الفوكس حتى بعد disable-user
    # (شفنا اللقطة بعد ما "عطّلناه"). بنشيله للمستخدم الحالي: المحاكي
    # بيتبني من جديد كل run فمفيش أثر دايم.
    pkg = "com.google.android.calendar"
    E.shell("pm disable-user --user 0 " + pkg)
    E.shell("am force-stop " + pkg)
    out = E.shell("pm uninstall --user 0 " + pkg)
    RESULTS["calendar_uninstall"] = ((out.stdout or "") + (out.stderr or "")).strip()[:200]
    disabled = E.shell("pm list packages -d").stdout or ""
    RESULTS["calendar_disabled"] = pkg in disabled
    log("calendar:", RESULTS["calendar_uninstall"], "disabled:", RESULTS["calendar_disabled"])


def dump_crash_log(tag):
    """بيحفظ logcat كامل + أسطر الكراش في perf-artifacts والنتيجة."""
    try:
        full = E.shell("logcat -d").stdout or ""
        path = os.path.join(OUT, "logcat-%s.txt" % tag)
        with open(path, "w") as f:
            f.write(full)
        crashes = [
            l for l in full.splitlines()
            if "FATAL EXCEPTION" in l or "AndroidRuntime" in l or "ANR in" in l
        ]
        RESULTS["crash_%s" % tag] = crashes[-40:]
        log("crash lines", tag, len(crashes))
    except Exception as exc:  # noqa: BLE001
        log("dump_crash_log failed:", exc)


def chat_rows(ns):
    """صفوف المحادثات: بنستبعد شريط الحالات (مفيهوش وقت) ونفضّل صف فيه وقت."""
    rows = [n for n in ns if (n["t"] or n["d"]) and 300 < n["y"] < 2000]
    with_time = [
        n for n in rows
        if re.search(r"\d{1,2}:\d{2}", (n["t"] or "") + " " + (n["d"] or ""))
    ]
    return with_time or rows


def goto_chat_list():
    """نرجع لقائمة المحادثات من غير ما نقتل التطبيق.

    `back_to_chat_list` بتدوس BACK لحد ٤ مرات؛ لو الشاشة مش معروفة
    (أو القايمة اتغيّرت) الدوسات دي بتقفل التطبيق وتودّينا للانشر،
    وبعدها أي دوسة على "صف محادثة" بتروح على أيقونة تطبيق تاني
    (شفنا Calendar والانشر في اللقطات). هنا بنرجّع التطبيق بـam start.
    """
    if E.at_chat_list():
        return True
    E.shell("am start -n " + ACT)
    time.sleep(2.5)
    if E.at_chat_list():
        return True
    E.shell("input keyevent 4")
    time.sleep(1.5)
    if E.at_chat_list():
        return True
    E.shell("am start -n " + ACT)
    time.sleep(2.5)
    return E.at_chat_list()


def measure_chat_open():
    ensure_foreground()
    goto_chat_list()
    time.sleep(2)
    ns = E.nodes(E.ui("list"))
    rows = chat_rows(ns)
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
    if ms is None:
        # الشات ما فتحش: غالبًا التطبيق مات أو رجع للانشر. بنجمع الدليل.
        dump_crash_log("chat_open")
        resumed = E.shell("dumpsys activity activities | grep -i mResumedActivity").stdout or ""
        RESULTS["resumed_after_chat_tap"] = resumed.strip()[:200]
        alive = E.shell("pidof " + PKG).stdout or ""
        RESULTS["app_alive_after_chat_tap"] = bool(alive.strip())
    return ms is not None


def measure_send():
    ensure_foreground()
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


# ---------- طابور الإرسال أوف لاين ----------
def dev_ms():
    """ساعة الجهاز بالمللي (كل الفروق بتتحسب من نفس الساعة)."""
    out = (E.shell("date +%s%3N").stdout or "").strip()
    return int(out) if out.isdigit() else None


def net_up():
    r = E.shell("ping -c 1 -W 2 8.8.8.8", timeout=40)
    txt = (r.stdout or "") + (r.stderr or "")
    return ("1 received" in txt) or ("1 packets received" in txt)


def net_switch(on):
    """قطع/إرجاع الشبكة. الطيران بيقطع كل حاجة، وsvc زيادة تأمين."""
    if on:
        E.shell("cmd connectivity airplane-mode disable", timeout=60)
        E.shell("svc wifi enable", timeout=60)
        E.shell("svc data enable", timeout=60)
    else:
        E.shell("cmd connectivity airplane-mode enable", timeout=60)
        time.sleep(1.5)
        E.shell("svc wifi disable", timeout=60)
        E.shell("svc data disable", timeout=60)


def measure_offline_queue():
    """الرسالة أوف لاين: تتحفظ على الجهاز (ساعة)، وتتبعت لوحدها لما النت يرجع.

    القياس: بنقطع الشبكة، بنبعت، بنتأكد إن الرسالة ظاهرة في الثريد،
    بنرجّع الشبكة، وبنسيب لقطات على فترات عشان علامة الحالة (ساعة → صح)
    تبان بالعين، وآخر حاجة بنشوف معاينة القايمة (اللي بتيجي من السيرفر).
    """
    res = {}
    RESULTS["offline"] = res
    ensure_foreground()
    if not E.composer_field() and not open_first_chat():
        res["error"] = "no composer"
        return
    tok = "offlineq%d" % (int(time.time()) % 100000)
    res["token"] = tok
    clear_logcat()

    # تحكم: لازم النت يكون شغال قبل ما نقطعه، وإلا "اتقطع" مالوش معنى.
    res["online_before_cut"] = net_up()
    net_switch(False)
    time.sleep(3)
    res["online_after_cut"] = net_up()
    if res["online_after_cut"]:
        E.shell("svc wifi disable", timeout=60)
        E.shell("svc data disable", timeout=60)
        time.sleep(3)
        res["online_after_cut"] = net_up()
    E.screencap("offline-cut")
    log("PERF offline cut online=", res["online_after_cut"])

    f = E.composer_field()
    if not f:
        res["error"] = "no composer after cut"
        return
    E.tap_xy(f["x"], f["y"], "composer-offline")
    # الكومبوزر بيبقى فيه بقايا من الزرع (اتأكد من لقطة offline-pending:
    # "perf seofflineq..."): بنفضّيه قبل الكتابة، وإلا الرسالة اللي بتتبعت
    # مش هي اللي بنقيسها.
    E.clear_field()
    E.type_text(tok)
    E.hide_kb()
    t_send = dev_ms()
    E.tap_send()
    time.sleep(8)

    ns = E.nodes(E.ui("offline-pending"))
    # الفقاعة مش الكومبوزر: بنستبعد حقول الكتابة من العد.
    hits = [
        n for n in ns
        if tok in ((n["t"] or "") + " " + (n["d"] or ""))
        and "EditText" not in (n["c"] or "")
    ]
    res["pending_visible"] = bool(hits)
    res["pending_nodes"] = len(hits)
    res["composer_has_token"] = any(
        tok in ((n["t"] or "") + " " + (n["d"] or "")) and "EditText" in (n["c"] or "")
        for n in ns
    )
    res["send_ack_while_offline"] = last_marks().get("send_ack")
    res["app_alive_offline"] = bool((E.shell("pidof " + PKG).stdout or "").strip())
    E.screencap("offline-pending")
    log("PERF offline pending visible=%s nodes=%d" % (res["pending_visible"], res["pending_nodes"]))

    net_switch(True)
    t_on = dev_ms()
    up = False
    for _ in range(30):
        if net_up():
            up = True
            break
        time.sleep(2)
    res["online_restored"] = up
    res["seconds_cut_to_restore"] = round((t_on - t_send) / 1000.0, 1) if (t_on and t_send) else None
    # لقطات كل ~٢ ثانية: أول لقطة العلامة فيها بقت صح = وقت الإرسال الفعلي.
    shot_times = []
    for i in range(12):
        E.screencap("offline-t%02d" % (i * 2))
        shot_times.append(round(((dev_ms() or 0) - (t_on or 0)) / 1000.0, 1))
        time.sleep(2)
    res["shot_seconds_after_restore"] = shot_times

    # معاينة القايمة بتيجي من السيرفر: لو ظهرت يبقى الرسالة وصلت السيرفر
    goto_chat_list()
    seen = False
    for _ in range(15):
        ns = E.nodes(E.ui("offline-list"))
        if any(tok in ((n["t"] or "") + " " + (n["d"] or "")) for n in ns):
            seen = True
            break
        time.sleep(2)
    now = dev_ms()
    res["server_visible_in_list"] = seen
    res["seconds_restore_to_server"] = (
        round((now - t_on) / 1000.0, 1) if (now and t_on) else None)
    res["send_ack_after_restore"] = last_marks().get("send_ack")
    E.screencap("offline-list")
    dump_crash_log("offline")
    log("PERF offline done", json.dumps(res, ensure_ascii=False))


def main():
    log("=== PERF start", time.strftime("%F %T"), "label", LABEL)
    E.adb("wait-for-device", timeout=300)
    for _ in range(90):
        if "1" in (E.shell("getprop sys.boot_completed").stdout or ""):
            break
        time.sleep(4)
    E.shell("wm dismiss-keyguard")
    E.shell("input keyevent 82")
    # بعد الإقلاع مش قبله: quiet_google_apps كانت بتتنادى قبل
    # wait-for-device فالأوامر كانت بتروح على الفاضي.
    quiet_google_apps()
    E.shell("pm grant %s android.permission.POST_NOTIFICATIONS" % PKG)
    RESULTS["screen"] = list(E.screen_size())

    measure_boot()

    # الدخول
    E.shell("monkey -p %s -c android.intent.category.LAUNCHER 1" % PKG)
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
        # الرام والتطبيق لسه شغال جوه الشات (قبل ما نقفل الشات).
        RESULTS["memory_in_chat"] = measure_memory()
        net = net_mark("send", net)
        # طابور أوف لاين: بيقطع الشبكة ويرجّعها، فبعد كل قياسات النت.
        try:
            measure_offline_queue()
        except Exception as exc:  # noqa: BLE001
            RESULTS["offline"] = {"error": str(exc)}
            log("PERF offline failed:", exc)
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


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # noqa: BLE001
        RESULTS["error"] = str(e)
        save()
        log("PERF ERROR", e)
        raise
