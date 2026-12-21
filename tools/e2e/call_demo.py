#!/usr/bin/env python3
"""Two emulators, one real call: A calls B, B accepts, timer runs."""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import android_e2e as A  # noqa: E402

DEV_A = os.environ.get("DEV_A", "emulator-5554")
DEV_B = os.environ.get("DEV_B", "emulator-5556")


def dev(serial):
    os.environ["ANDROID_SERIAL"] = serial
    A.log("DEVICE", serial)


def open_chat_with(user):
    if not A.back_to_chat_list():
        return False
    if not A.tap_fab():
        return False
    A.tap("محادثة جديدة", timeout=12)
    if not A.wait_for("اسم المستخدم", timeout=15):
        return False
    A.fill(0, user)
    A.hide_kb()
    A.tap("افتح", timeout=10)
    return A.wait_for("اكتب رسالة", timeout=30)


def grant(serial):
    dev(serial)
    for p in ("android.permission.RECORD_AUDIO", "android.permission.POST_NOTIFICATIONS"):
        A.shell("pm grant %s %s" % (A.PKG, p))


def main():
    A.log("=== call demo start", time.strftime("%F %T"))
    A.adb("wait-for-device", timeout=300)
    grant(DEV_B)
    dev(DEV_B)
    A.launch()
    if not A.login_or_signup(A.PEER_EMAIL, A.PEER_PASSWORD, A.PEER_USER, A.PEER_NAME, "B"):
        A.fail("CALL", "B login failed")
    if not open_chat_with(A.ME_USER):
        A.log("WARN B could not open chat with A")
    A.screencap("B-chat-open")
    grant(DEV_A)
    dev(DEV_A)
    A.launch()
    if not A.login_or_signup(A.EMAIL, A.PASSWORD, A.ME_USER, A.ME_NAME, "A"):
        A.fail("CALL", "A login failed")
    if not open_chat_with(A.PEER_USER):
        A.fail("CALL", "A could not open chat with B")
    A.screencap("A-chat-open")
    rec = A.demo_record_start()
    try:
        A.tap("مكالمة صوتية", timeout=10, label="call")
        time.sleep(5)
        A.screencap("A-calling")
        dev(DEV_B)
        time.sleep(2)
        A.screencap("B-incoming")
        A.ui("B-incoming-ui")
        if A.tap("قبول", timeout=20, label="accept"):
            A.log("B accepted")
        else:
            A.fail("CALL", "B showed no accept button")
        time.sleep(4)
        A.screencap("B-in-call")
        dev(DEV_A)
        time.sleep(4)
        A.screencap("A-connected-1")
        time.sleep(10)
        A.screencap("A-connected-2")
        A.ui("A-call-ui")
    finally:
        A.demo_record_stop(rec)
    A.log("=== call demo end", A.FAILS)

if __name__ == "__main__":
    main()
