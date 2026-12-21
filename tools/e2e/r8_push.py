#!/usr/bin/env python3
"""اختبار إشعار حقيقي على نسخة R8.

التطبيق بيسجّل دخول، بيتصغّر (HOME)، وبعدين بنستنى إشعار من تطبيقنا يوصل
من الطرف التاني. مفيش إشارة git هنا: بنطبع READY مع رقم التشغيلة، وبنستنى
كام دقيقة. أي إشعار جديد = نجاح.

الاستخدام:
    python3 tools/e2e/r8_push.py
المتغيرات: E2E_EMAIL، E2E_PASSWORD، RUN_ID (اختياري).
"""
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import android_e2e as E  # noqa: E402
from r8_smoke import (  # noqa: E402
    RESULTS,
    fg_pkg,
    login_direct,
    log_fg,
    step,
    write,
)

OUT = os.path.abspath("r8-push")
os.makedirs(OUT, exist_ok=True)
E.OUT = OUT

WAIT_SECONDS = int(os.environ.get("PUSH_WAIT_SECONDS", "300"))


def app_notifications():
    """عدد إشعارات تطبيقنا الظاهرة دلوقتي."""
    out = E.shell("dumpsys notification --noredact").stdout or ""
    return out.count("pkg=com.abdullah.messenger")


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

    E.launch()
    time.sleep(4)
    E.dismiss_system_dialogs()
    step("app_runs", fg_pkg(), "")

    logged = False
    if E.wait_for("الإيميل", timeout=30, tag="push-signin"):
        logged = login_direct()
    else:
        logged = E.at_chat_list()
    if not logged and E.at_chat_list():
        logged = True
    E.screencap("after-login")
    step("login", logged)
    if not logged:
        log_fg("login-failed")
        return

    token = E.shell("logcat -d | grep -i 'FirebaseApp.*token\\|FirebaseMessaging.*token' | tail -3").stdout or ""
    step("fcm_token", bool(token.strip()), token.strip()[-80:])

    # تصغير التطبيق وسيب الشاشة للطرف التاني.
    E.shell("input keyevent 3")
    time.sleep(4)
    E.screencap("home")
    base = app_notifications()
    run_id = os.environ.get("RUN_ID", "local")
    print("READY_BACKGROUNDED run=%s baseline=%d" % (run_id, base), flush=True)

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
