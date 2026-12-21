#!/usr/bin/env python3
"""اختبار إشعار حقيقي على نسخة R8.

التطبيق بيسجّل دخول، بيقرأ الـusername بتاعه من شاشة البروفايل، بيبعت رسالة
للطرف التاني (محادثة الويب اللي موجودة أصلاً)، بيتصغّر، وبعدين بنستنى إشعار
واحد من تطبيقنا. مفيش إشارة git: بنطبع READY مع رقم التشغيلة.

المتغيرات: E2E_EMAIL، E2E_PASSWORD، RUN_ID (اختياري)، PUSH_WAIT_SECONDS.
"""
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import android_e2e as E  # noqa: E402
from r8_smoke import (  # noqa: E402
    RESULTS,
    clear_anr,
    fg_pkg,
    logged_in,
    login_direct,
    log_fg,
    no_soft_keyboard,
    step,
    write,
)

OUT = os.path.abspath("r8-push")
os.makedirs(OUT, exist_ok=True)
E.OUT = OUT

WAIT_SECONDS = int(os.environ.get("PUSH_WAIT_SECONDS", "600"))
# محادثات اختبار معروفة على الحساب؛ مش بنبعت لحد تاني بالغلط.
PEERS = ("اختبار ويب", "جروب ويب", "webt2122")


def app_notifications():
    """عدد إشعارات تطبيقنا الظاهرة دلوقتي."""
    out = E.shell("dumpsys notification --noredact").stdout or ""
    return out.count("pkg=com.abdullah.messenger")


def own_username():
    """الـusername بتاع الحساب اللي التطبيق داخل بيه، من شاشة البروفايل."""
    ns = E.nodes(E.ui("nav"))
    icon = None
    for n in ns:
        label = ((n["t"] or "") + " " + (n["d"] or "")).strip()
        if any(k in label for k in ("الملف الشخصي", "حسابي", "الملف", "profile", "Profile")):
            icon = n
            break
    if not icon:
        top = [n for n in ns if n.get("ck") == "true" and n["y"] < 130 and n["x"] < 170]
        icon = sorted(top, key=lambda i: i["x"])[0] if top else None
    if not icon:
        print("USERNAME not-found (no profile icon)", flush=True)
        return None
    E.shell("input tap %d %d" % (icon["x"], icon["y"]))
    time.sleep(4)
    E.screencap("profile")
    ns2 = E.nodes(E.ui("profile"))
    for n in ns2:
        for cand in (n["t"], n["d"]):
            c = (cand or "").strip()
            if c.startswith("@") and len(c) > 3:
                print("USERNAME %s" % c, flush=True)
                return c
    joined = " | ".join((n["t"] or "") for n in ns2 if (n["t"] or "").strip())
    print("USERNAME not-found texts=%s" % joined[-180:], flush=True)
    return None


def send_to_peer(text):
    """بيبعت رسالة لمحادثة اختبار معروفة عشان الطرف التاني يرد عليها."""
    E.launch()
    time.sleep(5)
    E.dismiss_system_dialogs()
    time.sleep(2)
    ns = E.nodes(E.ui("peer-rows"))
    row = None
    for name in PEERS:
        hits = [
            n for n in ns
            if name in ((n["t"] or "") + " " + (n["d"] or "")) and n["y"] > 200
        ]
        if hits:
            row = max(hits, key=lambda i: i["y"])
            print("PEER_ROW %s y=%d" % (name, row["y"]), flush=True)
            break
    if not row:
        print("PEER_ROW not-found", flush=True)
        return False
    E.shell("input tap %d %d" % (row["x"], row["y"]))
    ready = False
    for _ in range(2):
        t0 = time.time()
        while time.time() - t0 < 20:
            if E.composer_field():
                ready = True
                break
            time.sleep(1)
        if ready:
            break
        E.dismiss_system_dialogs()
        time.sleep(2)
        E.shell("input tap %d %d" % (row["x"], row["y"]))
    if not ready:
        print("PEER_CHAT not-open", flush=True)
        return False
    comp = E.composer_field()
    E.tap_xy(comp["x"], comp["y"], "composer")
    E.type_text(text)
    time.sleep(1)
    btn = None
    for n in E.nodes(E.ui("send")):
        label = ((n["t"] or "") + " " + (n["d"] or "")).strip()
        if label in ("إرسال", "ارسال", "send", "Send"):
            btn = n
            break
    if btn:
        E.shell("input tap %d %d" % (btn["x"], btn["y"]))
        print("TAP_SEND_BTN %d,%d" % (btn["x"], btn["y"]), flush=True)
    else:
        E.shell("input keyevent 66")
        print("SEND_ENTER", flush=True)
    time.sleep(5)
    E.screencap("after-peer-send")
    texts = E.summary(E.nodes(E.ui("after-peer-send")))
    ok = text in (texts or "")
    print("PEER_SEND %s" % ("OK" if ok else "FAIL"), flush=True)
    return ok


def main():
    E.adb("wait-for-device", timeout=300)
    for _ in range(60):
        if "1" in (E.shell("getprop sys.boot_completed").stdout or ""):
            break
        time.sleep(3)
    E.shell("wm dismiss-keyguard")
    E.shell("input keyevent 82")
    E.shell("pm grant %s android.permission.POST_NOTIFICATIONS" % E.PKG)
    E.shell("appops set %s POST_NOTIFICATION allow" % E.PKG)
    E.shell("cmd deviceidle whitelist +%s" % E.PKG)
    no_soft_keyboard()

    E.launch()
    time.sleep(6)
    clear_anr()
    E.dismiss_system_dialogs()
    if not fg_pkg():
        # المحاكي بطيء؛ محاولة فتح تانية قبل ما نحكم على النسخة.
        E.launch()
        time.sleep(6)
        clear_anr()
    step("app_runs", fg_pkg(), "")

    logged = False
    if E.wait_for("الإيميل", timeout=30, tag="push-signin"):
        logged = login_direct()
    else:
        logged = E.at_chat_list()
    if not logged and (E.at_chat_list() or logged_in()):
        logged = True
    E.screencap("after-login")
    step("login", logged)
    if not logged:
        log_fg("login-failed")
        return

    user = own_username()
    step("username_read", bool(user), user or "")

    stamp = "R8 push test %s" % time.strftime("%H:%M")
    sent = send_to_peer(stamp)
    step("peer_send", sent, stamp)

    token = E.shell(
        "logcat -d | grep -i 'FirebaseApp.*token\\|FirebaseMessaging.*token' | tail -3"
    ).stdout or ""
    step("fcm_token", bool(token.strip()), token.strip()[-80:])

    # تصغير التطبيق وسيب الشاشة للطرف التاني.
    E.shell("input keyevent 3")
    time.sleep(4)
    E.screencap("home")
    base = app_notifications()
    run_id = os.environ.get("RUN_ID", "local")
    print("READY_BACKGROUNDED run=%s user=%s baseline=%d" % (run_id, user or "?", base), flush=True)

    found = False
    t0 = time.time()
    while time.time() - t0 < WAIT_SECONDS:
        now = app_notifications()
        if now > base:
            found = True
            print("NOTIF_FOUND after %.0fs (%d -> %d)" % (time.time() - t0, base, now), flush=True)
            break
        time.sleep(3)
    E.screencap("after-wait")
    step("notification_arrived", found, "baseline=%d" % base)

    if found:
        E.shell("cmd statusbar expand-notifications")
        time.sleep(3)
        E.screencap("shade")
        E.shell("cmd statusbar collapse")


if __name__ == "__main__":
    try:
        main()
    except Exception:
        import traceback

        traceback.print_exc()
        step("harness", False, "exception")
    write()
    bad = [r for r in RESULTS if not r[1]]
    print("R8 PUSH %s" % ("PASS" if not bad else "FAIL"))
    sys.exit(0 if not bad else 1)
