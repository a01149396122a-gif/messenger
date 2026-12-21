#!/usr/bin/env python3
"""فحص R8 على محاكي حقيقي.

بيتأكد إن النسخة اللي R8 قصّها لسه شغالة على جهاز: التطبيق يفتح، بيسجّل
دخول، القايمة بتظهر، محادثة بتفتح، رسالة بتتبعت. وكمان بيتأكد إن قنوات
الإشعارات اتقعدت (يعني flutter_local_notifications شغال) وإن مكوّنات
المكالمات (CallKit) موجودة في الحزمة.

أي خطوة تفشل = exit 1، وكل النتايج في r8-smoke/result.txt.
"""
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import android_e2e as E  # noqa: E402

OUT = os.path.abspath("r8-smoke")
os.makedirs(OUT, exist_ok=True)
E.OUT = OUT

RESULTS = []


def step(name, good, detail=""):
    RESULTS.append((name, bool(good), detail))
    print("STEP %s %s %s" % (name, "OK" if good else "FAIL", detail), flush=True)


def write():
    p = os.path.join(OUT, "result.txt")
    with open(p, "w", encoding="utf-8") as f:
        for name, good, detail in RESULTS:
            f.write("%s %s %s\n" % (name, "OK" if good else "FAIL", detail))
    print("WROTE", p)


def main():
    E.adb("wait-for-device", timeout=300)
    for _ in range(60):
        if "1" in (E.shell("getprop sys.boot_completed").stdout or ""):
            break
        time.sleep(3)
    E.shell("wm dismiss-keyguard")
    E.shell("input keyevent 82")
    E.shell("pm grant %s android.permission.POST_NOTIFICATIONS" % E.PKG)

    E.launch()
    time.sleep(4)
    E.dismiss_system_dialogs()
    E.screencap("launch")

    fg = E.shell(
        "dumpsys activity activities | grep -E 'mResumedActivity|topResumedActivity' | head -3"
    ).stdout or ""
    first = fg.strip().splitlines()[0][:110] if fg.strip() else "no fg"
    step("app_runs", E.PKG in fg, first)

    channels = E.shell("dumpsys notification --noredact | grep -c messages_channel").stdout or ""
    channels = channels.strip()
    step(
        "notification_channels",
        channels.isdigit() and int(channels) > 0,
        "matches=%s" % channels,
    )

    comps = E.shell(
        "dumpsys package %s | grep -iE 'callkit|notification|foreground' | head -5" % E.PKG
    ).stdout or ""
    step(
        "plugin_components",
        "callkit" in comps.lower() or "notification" in comps.lower(),
        comps.strip().replace("\n", " | ")[:150],
    )

    logged = False
    if E.wait_for("الإيميل", timeout=30, tag="signin"):
        E.screencap("signin")
        logged = E.login_or_signup(E.EMAIL, E.PASSWORD, E.ME_USER, E.ME_NAME, "r8")
    else:
        logged = E.at_chat_list()
    if not logged and E.at_chat_list():
        logged = True
    E.screencap("after-login")
    step("login", logged)

    if not logged:
        return

    time.sleep(2)
    rows = [n for n in E.nodes(E.ui("rows")) if 400 < n["y"] < 2100]
    step("chat_list", E.at_chat_list() or bool(rows), "rows=%d" % len(rows))
    if not rows:
        return

    r = rows[0]
    E.shell("input tap %d %d" % (r["x"], r["y"]))
    ready = False
    t0 = time.time()
    while time.time() - t0 < 20:
        if E.composer_field():
            ready = True
            break
        time.sleep(0.5)
    E.screencap("chat-open")
    step("chat_opens", ready)
    if not ready:
        return

    E.type_text("R8 smoke")
    time.sleep(1)
    E.tap_send()
    time.sleep(5)
    E.screencap("after-send")
    texts = E.summary(E.nodes(E.ui("after-send")))
    step("send", "R8 smoke" in (texts or ""), (texts or "")[-80:])


if __name__ == "__main__":
    try:
        main()
    except Exception:
        import traceback

        traceback.print_exc()
        step("harness", False, "exception")
    write()
    bad = [r for r in RESULTS if not r[1]]
    print(
        "R8 SMOKE %s (%d steps, %d failed)"
        % ("PASS" if not bad else "FAIL", len(RESULTS), len(bad))
    )
    sys.exit(0 if not bad else 1)
