#!/usr/bin/env python3
"""قياس استهلاك الشبكة الحقيقي للتطبيق على المحاكي.

بيقرا عدّادات rx/tx للـuid بتاع التطبيق من `dumpsys netstats detail` قبل وبعد
كل مرحلة: ٢٠ رسالة نصية، ١٥ دقيقة في المقدمة، ١٥ دقيقة في الخلفية.

الاستخدام: python3 tools/e2e/net_meter.py <apk>
"""
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import android_e2e as E  # noqa: E402
from r8_smoke import (  # noqa: E402
    clear_anr,
    fg_pkg,
    logged_in,
    login_direct,
    log_fg,
    no_soft_keyboard,
)

OUT = os.path.abspath("net-meter")
os.makedirs(OUT, exist_ok=True)
E.OUT = OUT

MESSAGES = 20
IDLE_SECONDS = int(os.environ.get("NET_IDLE_SECONDS", "900"))
PEERS = ("اختبار ويب", "جروب ويب", "الرسائل المحفوظة")


def launch_app():
    """فتح التطبيق بـam start مباشرة.

    `input keyevent 82` (MENU) على اللانشر بيفتح قائمة «Wallpaper & style /
    Widgets / Home settings»، وmonkey ساعات مش بيلاقي نشاط بعد تثبيت جديد،
    فالتطبيق مابييجيش للمقدمة والقياس كله يقع (حصل في net-1 وr8-compare).
    """
    E.shell("am force-stop %s" % E.PKG)
    E.launch()  # monkey — المسار اللي اشتغل في كل تشغيلات r8-emu
    if fg_pkg():
        return True
    out = E.shell("am start -n %s/.MainActivity" % E.PKG)
    txt = ((out.stdout or "") + (out.stderr or "")).replace("\n", " | ")[:220]
    print("LAUNCH_FALLBACK %s" % txt, flush=True)
    time.sleep(6)
    return fg_pkg()


def uid_of():
    out = E.shell("pm list packages -U %s" % E.PKG).stdout or ""
    m = re.search(r"uid:(\d+)", out)
    return int(m.group(1)) if m else None


def net_totals(uid, tag="", raw=False):
    out = E.shell("dumpsys netstats detail").stdout or ""
    if raw:
        idx = out.find("userId=%d" % uid)
        print("NETSTATS_SAMPLE %s" % out[max(0, idx - 200):idx + 600].replace("\n", " | "), flush=True)
    rx = tx = 0
    active = False
    for line in out.splitlines():
        s = line.strip()
        if s.startswith("ident="):
            active = ("userId=%d}" % uid) in s or ("userId=%d," % uid) in s
            continue
        if not active:
            continue
        m1 = re.search(r"rb=(\d+)", s)
        m2 = re.search(r"tb=(\d+)", s)
        if m1:
            rx += int(m1.group(1))
        if m2:
            tx += int(m2.group(1))
    print("NET %s rx=%d tx=%d" % (tag, rx, tx), flush=True)
    return rx, tx


def open_peer():
    launch_app()
    time.sleep(5)
    E.dismiss_system_dialogs()
    time.sleep(2)
    ns = E.nodes(E.ui("net-rows"))
    row = None
    for name in PEERS:
        hits = [n for n in ns if name in ((n["t"] or "") + " " + (n["d"] or "")) and n["y"] > 200]
        if hits:
            row = max(hits, key=lambda i: i["y"])
            print("PEER %s y=%d" % (name, row["y"]), flush=True)
            break
    if not row:
        return False
    E.shell("input tap %d %d" % (row["x"], row["y"]))
    for _ in range(20):
        if E.composer_field():
            return True
        time.sleep(1)
    return False


def send_text(text):
    comp = E.composer_field()
    if not comp:
        return False
    E.tap_xy(comp["x"], comp["y"], "composer")
    E.type_text(text)
    time.sleep(0.6)
    btn = None
    for n in E.nodes(E.ui("net-send")):
        label = ((n["t"] or "") + " " + (n["d"] or "")).strip()
        if label in ("إرسال", "ارسال", "send", "Send"):
            btn = n
            break
    if btn:
        E.shell("input tap %d %d" % (btn["x"], btn["y"]))
    else:
        E.shell("input keyevent 66")
    time.sleep(1.2)
    return True


def main():
    apk = sys.argv[1] if len(sys.argv) > 1 else "../app-r8.apk"
    dry = os.path.exists(os.path.join(HERE, "net_dry.flag"))
    E.adb("wait-for-device", timeout=300)
    for _ in range(60):
        if "1" in (E.shell("getprop sys.boot_completed").stdout or ""):
            break
        time.sleep(3)
    E.shell("wm dismiss-keyguard")
    E.shell("pm grant %s android.permission.POST_NOTIFICATIONS" % E.PKG)
    E.shell("settings put global zen_mode 1")
    no_soft_keyboard()

    inst = E.adb("install", "-r", apk, timeout=300)
    print("INSTALL %s" % ("OK" if "Success" in ((inst.stdout or "") + (inst.stderr or "")) else "FAIL"), flush=True)

    ok = launch_app()
    clear_anr()
    E.dismiss_system_dialogs()
    if not ok:
        ok = launch_app()
    print("LAUNCH ok=%s" % ok, flush=True)
    if dry:
        # تشخيص أوسع: أوامر الفتح بمخرجاتها الكاملة + حالة النافذة واللوج.
        o1 = E.shell("am start -W -n %s/.MainActivity" % E.PKG, timeout=120)
        print("DRY_AMSTART %s" % (((o1.stdout or "") + (o1.stderr or "")).replace("\n", " | ")[:400]), flush=True)
        time.sleep(4)
        o2 = E.shell("monkey -p %s -c android.intent.category.LAUNCHER 1" % E.PKG, timeout=120)
        print("DRY_MONKEY %s" % (((o2.stdout or "") + (o2.stderr or "")).replace("\n", " | ")[:300]), flush=True)
        time.sleep(4)
        w = E.shell("dumpsys window | grep -E 'mCurrentFocus|mFocusedApp' | head -4").stdout or ""
        print("DRY_FOCUS %s" % w.strip().replace("\n", " | ")[:300], flush=True)
        lg = E.shell("logcat -d -b all -t 3000 | grep -iE 'messenger|ActivityTaskManager|AndroidRuntime' | tail -25").stdout or ""
        print("DRY_LOGCAT %s" % lg.strip().replace("\n", " | ")[:1200], flush=True)
        pk = E.shell("pm list packages -U %s" % E.PKG).stdout or ""
        res = E.shell("cmd package resolve-activity --brief %s" % E.PKG).stdout or ""
        act = E.shell("dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity' | head -2").stdout or ""
        log = E.shell("logcat -d -t 200 | grep -iE 'messenger|AndroidRuntime' | tail -12").stdout or ""
        print("DRY_PKG %s" % pk.strip(), flush=True)
        print("DRY_RESOLVE %s" % res.strip().replace("\n", " | ")[:200], flush=True)
        print("DRY_ACT %s" % act.strip().replace("\n", " | ")[:200], flush=True)
        print("DRY_LOG %s" % log.strip().replace("\n", " | ")[:900], flush=True)
        return
    logged = False
    if E.wait_for("الإيميل", timeout=30, tag="net-signin"):
        logged = login_direct()
    else:
        logged = E.at_chat_list()
    if not logged and (E.at_chat_list() or logged_in()):
        logged = True
    print("LOGIN %s" % ("OK" if logged else "FAIL"), flush=True)
    if not logged:
        log_fg("net-login-failed")
        return

    uid = uid_of()
    print("UID %s" % uid, flush=True)
    if uid is None:
        return

    rx0, tx0 = net_totals(uid, "msg-before", raw=True)
    if not open_peer():
        print("PEER_CHAT FAIL", flush=True)
        return
    sent = 0
    for i in range(MESSAGES):
        if send_text("net test message %02d abcdefgh" % (i + 1)):
            sent += 1
    time.sleep(6)
    rx1, tx1 = net_totals(uid, "msg-after")
    per_msg_tx = (tx1 - tx0) / sent if sent else None
    per_msg_rx = (rx1 - rx0) / sent if sent else None
    print("MSG sent=%d tx_total=%d rx_total=%d per_msg_tx=%s per_msg_rx=%s"
          % (sent, tx1 - tx0, rx1 - rx0, per_msg_tx, per_msg_rx), flush=True)

    E.screencap("fg-start")
    rx2a, tx2a = net_totals(uid, "fg-before")
    t0 = time.time()
    time.sleep(IDLE_SECONDS)
    rx2b, tx2b = net_totals(uid, "fg-after")
    mins = (time.time() - t0) / 60.0
    fg_rx_h = (rx2b - rx2a) / mins * 60 if mins else 0
    fg_tx_h = (tx2b - tx2a) / mins * 60 if mins else 0
    print("FG_IDLE minutes=%.1f rx=%d tx=%d rx_per_h=%.0f tx_per_h=%.0f"
          % (mins, rx2b - rx2a, tx2b - tx2a, fg_rx_h, fg_tx_h), flush=True)
    E.screencap("fg-end")

    E.shell("input keyevent 3")
    time.sleep(2)
    E.shell("input keyevent 26")
    time.sleep(2)
    rx3a, tx3a = net_totals(uid, "bg-before")
    t0 = time.time()
    time.sleep(IDLE_SECONDS)
    rx3b, tx3b = net_totals(uid, "bg-after")
    mins = (time.time() - t0) / 60.0
    bg_rx_h = (rx3b - rx3a) / mins * 60 if mins else 0
    bg_tx_h = (tx3b - tx3a) / mins * 60 if mins else 0
    print("BG_IDLE minutes=%.1f rx=%d tx=%d rx_per_h=%.0f tx_per_h=%.0f"
          % (mins, rx3b - rx3a, tx3b - tx3a, bg_rx_h, bg_tx_h), flush=True)

    lines = [
        "metric value",
        "messages_sent %d" % sent,
        "bytes_per_msg_tx %.0f" % (per_msg_tx or 0),
        "bytes_per_msg_rx %.0f" % (per_msg_rx or 0),
        "fg_idle_rx_per_hour %.0f" % fg_rx_h,
        "fg_idle_tx_per_hour %.0f" % fg_tx_h,
        "bg_idle_rx_per_hour %.0f" % bg_rx_h,
        "bg_idle_tx_per_hour %.0f" % bg_tx_h,
        "idle_window_minutes %.1f" % (IDLE_SECONDS / 60.0),
    ]
    with open(os.path.join(OUT, "net.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print("NET_TABLE\n" + "\n".join(lines), flush=True)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        import traceback
        traceback.print_exc()
    sys.exit(0)
