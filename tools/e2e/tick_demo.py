#!/usr/bin/env python3
"""Two emulators: A sends a message, B reads it, and A's tick must change.

ده البند اللي عبدالله شكا منه: «التيك عالق على الساعة». التست مش بيبص على
لقطة كاملة — بيقصّ ركن الفقاعة اللي فيه العلامة ويقارن الهاش قبل وبعد ما
الطرف التاني يقرا. **لو الهاش ما اتغيّرش، العلامة ما اتغيّرتش، والتست يفشل.**

ليه مش بنقرا الحالة من XML؟ لأن أيقونة العلامة مش بتحمل نص ولا
`content-desc` — اللي بيبان للمستخدم هو البكسلات. والـffmpeg موجود في
الـjob أصلاً (بيتثبّت لسيناريو الفيديو).
"""
import hashlib
import os
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import android_e2e as A  # noqa: E402

DEV_A = os.environ.get("DEV_A", "emulator-5554")
DEV_B = os.environ.get("DEV_B", "emulator-5556")

# أبعاد ركن العلامة جوه الفقاعة الصادرة. ٥٦×٢٨ كفاية تغطي أيقونة العلامة
# والمسافة اللي حواليها، وصغيرة عشان ما تدخّلش الساعة أو نص الرسالة.
TICK_W = 56
TICK_H = 28


def dev(serial):
    os.environ["ANDROID_SERIAL"] = serial
    A.log("DEVICE", serial)


def open_chat_with(user):
    if not A.back_to_chat_list():
        return False
    if not A.tap_fab():
        return False
    # «محادثة جديدة» عنوان الشيت مش زرار؛ الخيار هو «باسم المستخدم».
    A.tap("باسم المستخدم", timeout=12)
    if not A.wait_for("اسم المستخدم", timeout=15):
        return False
    A.enter_new_chat_user(user)
    # الكيبورد بيفضل مفتوح: زر «ابدأ المحادثة» فوقه (y≈1400، والكيبورد
    # بيبدأ ~1500). و`hide_kb` (BACK) كان بيقفل الكيبورد فنتيجة البحث
    # تختفي والشيت يرجع فاضي — الرن 52810242270 التقط النتيجة **قبل**
    # hide_kb، والرن 52817162663 بعدها ملقاش الزرار.
    A.tap_start_chat(timeout=15)
    return A.wait_chat_open(timeout=30)


def record_voice():
    """ضغطة مطوّلة على زر «تسجيل صوتي» — الرسالة الصوتية بتتبعت لوحدها.

    عبدالله بيشتكي من مسار الصوت، والتسجيل بيمشي في نفس مسار الإرسال
    والعلامة، فبيدينا ✓✓ وبيختبر الصوت في نفس الوقت.
    """
    f = A.composer_field()
    if not f:
        A.log("record: الكومبوزر مش موجود")
        return False
    ns = A.nodes(A.ui("voice-btn"))
    btn = next((n for n in ns if "تسجيل صوتي" in n["d"] or "تسجيل صوتي" in n["t"]), None)
    if btn is None:
        A.log("record: زر التسجيل مش موجود")
        return False
    # ضغطة مطوّلة: swipe لنفس النقطة بمدة ٢٠٠٠ مللي.
    A.shell("input swipe %d %d %d %d 2000" % (btn["x"], btn["y"], btn["x"], btn["y"]))
    A.log("record: ضغط مطوّل على", btn["x"], btn["y"])
    time.sleep(4)
    return True


def voice_bubble(tag):
    """آخر فقاعة صوتية في الشجرة."""
    ns = A.nodes(A.ui(tag))
    cands = [n for n in ns if "تسجيل صوتي" in n["d"] and n["y"] < 2000]
    if not cands:
        return None
    return max(cands, key=lambda n: n["y2"])


def sticker_send():
    """يفتح لوحة الملصقات ويدوس أول ملصق — الرسالة بتتبعت لوحدها."""
    f = A.composer_field()
    if not f:
        A.log("sticker: الكومبوزر مش موجود")
        return False
    w, _ = A.screen_size()
    A.tap_xy(w - 60, f["y"], "sticker-btn")
    time.sleep(2.5)
    ns = A.nodes(A.ui("stickers"))
    cands = [
        n for n in ns
        if "ملصق" in n["d"] and n["y"] < f["y"] - 200
    ]
    if not cands:
        A.log("sticker: مفيش ملصقات في اللوحة")
        return False
    n = cands[0]
    A.log("sticker: بدوس", n["d"][:40])
    A.tap_xy(n["x"], n["y"], "sticker-1")
    return True


def sticker_bubble(tag):
    """آخر فقاعة ملصق في الشجرة (اللي لسه اتبعتت)."""
    ns = A.nodes(A.ui(tag))
    cands = [n for n in ns if "ملصق" in n["d"]]
    if not cands:
        return None
    return max(cands, key=lambda n: n["y2"])


def bubble_of(text, tag):
    """الفقاعة اللي فيها نص الرسالة — عشان نعرف فين ركن العلامة."""
    for n in A.nodes(A.ui(tag)):
        if n["t"] == text or text in n["t"]:
            return n
    return None


def tick_hash(bubble, tag):
    """هاش ركن العلامة في الفقاعة."""
    png = os.path.join(A.OUT, "%s.png" % tag)
    subprocess.run(
        ["bash", "-c", "adb exec-out screencap -p > %s" % png],
        check=False,
    )
    x = max(0, bubble["x2"] - TICK_W - 4)
    y = max(0, bubble["y2"] - TICK_H - 2)
    crop = os.path.join(A.OUT, "%s-tick.png" % tag)
    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-i", png,
         "-vf", "crop=%d:%d:%d:%d" % (TICK_W, TICK_H, x, y), crop],
        check=False,
    )
    if not os.path.exists(crop):
        return None
    with open(crop, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def main():
    where = "S8-tick"
    A.log("=== tick demo start", time.strftime("%F %T"))
    A.adb("wait-for-device", timeout=300)
    if not A.device_alive():
        A.inconclusive("setup", "مفيش جهاز متصل قبل بداية السيناريو")
        return

    # ── B: يدخل ويفتح المحادثة مع A، ويستنى ────────────────────────────
    dev(DEV_B)
    A.launch()
    if not A.login_or_signup(A.PEER_EMAIL, A.PEER_PASSWORD, A.PEER_USER, A.PEER_NAME, "B"):
        A.fail(where, "B login failed")
        return
    if not open_chat_with(A.ME_USER):
        A.log("WARN B could not open chat with A")
    A.back_to_chat_list()

    # ── A: يدخل ويبعت ──────────────────────────────────────────────────
    dev(DEV_A)
    A.launch()
    if not A.login_or_signup(A.EMAIL, A.PASSWORD, A.ME_USER, A.ME_NAME, "A"):
        A.fail(where, "A login failed")
        return
    if not open_chat_with(A.PEER_USER):
        A.fail(where, "A could not open chat with B")
        return

    text = "tick e2e %d" % int(time.time())
    f = A.composer_field()
    if not f:
        A.fail(where, "الكومبوزر مش موجود")
        return
    A.tap_xy(f["x"], f["y"], "composer")
    typed = A.type_and_verify(text, tag="composer")

    if typed:
        A.tap_send()
        if not A.wait_for(text, timeout=25):
            A.fail(where, "الرسالة مش ظاهرة بعد الإرسال")
            return
    else:
        # مسار الملصق: من غير كيبورد ولا كتابة خالص.
        #
        # `input text` بيكتب في حقول تسجيل الدخول عادي، وبيرفض الكومبوزر
        # (رن 52835433760: الحقل focused وtext="" مع IME مسجّل). الملصق
        # بيمشي في نفس مسار الإرسال والعلامة، فبيثبت ✓✓ من غير ما نلمس
        # الكيبورد.
        A.log("الكتابة فشلت — بنجرب تسجيل صوتي")
        path = "voice" if record_voice() else ""
        if not path:
            A.log("التسجيل مش متاح — بنجرب الملصق")
            if sticker_send():
                path = "sticker"
        if not path:
            # «مفيش مسار» مش بالضرورة فشل: لو الجهاز نفسه اختفى، النتيجة
            # ملها معنى — رن 52949757065 طبع FAIL هنا والمحاكي كان مات
            # (`device 'emulator-5554' not found` + كل الـdumps فشلت).
            if not A.device_alive():
                A.inconclusive(where, "المحاكي اختفى قبل ما الرسالة تتبعت — مفيش شجرة UI")
            else:
                A.fail(where, "الكتابة ولا التسجيل ولا الملصق وصلوا")
            return
        A.log("المسار البديل:", path)
        time.sleep(8)

    # العلامة لازم تكون وصلت على الأقل «اتبعتت» قبل ما نقارن.
    time.sleep(8)
    if typed:
        b = bubble_of(text, "A-bubble-before")
    elif path == "voice":
        b = voice_bubble("A-voice-before")
    else:
        b = sticker_bubble("A-sticker-before")
    if not b:
        A.fail(where, "مش لاقي الفقاعة في XML")
        return
    before = tick_hash(b, "A-before-read")
    A.log("tick hash before:", before)

    # ── S9: الإشعار والتطبيق مقفول (شكوى عبدالله الحقيقية) ────────────
    #
    # ده المسار اللي كان مكسور: `showFromPush` بيعرض الإشعار من الحمولة
    # وماكانش بينادي `mark_delivered`، فالمرسل يفضل ✓ واحدة. التست اللي
    # تحت بيقيس العلامة **قبل** ما B يفتح أي حاجة: لو اتغيّرت يبقى البلاغ
    # وصل من مسار الإشعار نفسه مش من فتح الشات.
    dev(DEV_B)
    A.adb("shell am force-stop %s" % A.PKG, timeout=30)
    time.sleep(2)
    A.log("S9: التطبيق على B مقفول")
    dev(DEV_A)
    time.sleep(15)
    A.screencap("A-after-notification")
    b_n = bubble_of(text, "A-bubble-notif")
    after_notif = tick_hash(b_n, "A-after-notification") if b_n else None
    A.log("tick hash after notification:", after_notif)

    # الإشعار نفسه ظهر على B؟
    dev(DEV_B)
    out = A.shell("dumpsys notification --noredact", timeout=60).stdout or ""
    shown = ("%s" % A.PKG) in out
    A.log("S9: إشعار ظاهر في الشريط:", shown)
    # `after_notif = None` معناها **الفقاعة مش موجودة على شاشة A**، مش إن
    # العلامة ما اتغيّرتش: `tick_hash` بترجّع None لو البحث عن نص الرسالة في
    # شجرة الـUI رجع فاضي. خلط الحالتين بيخلي الرن يقول «mark_delivered مش
    # بيتبعت» وهو ما قارنش حاجة أصلًا — وده اللي حصل في رن 52838794663.
    if after_notif is None:
        A.fail("S9-notif-closed",
               "الفقاعة مش موجودة على شاشة A بعد الإشعار (before=%s) — "
               "مفيش مقارنة علامة أصلًا" % before)
    elif before and after_notif != before:
        A.ok("S9-notif-closed")
    else:
        A.fail("S9-notif-closed",
               "العلامة ما اتغيّرتش من الإشعار والفقاعة موجودة (before=%s after=%s) — "
               "mark_delivered مش بيتبعت من مسار الإشعار" % (before, after_notif))

    # ── B: يقرا ────────────────────────────────────────────────────────
    dev(DEV_B)
    A.launch()
    if not open_chat_with(A.ME_USER):
        A.fail(where, "B مش قادر يفتح المحادثة لقراءة الرسالة")
        return
    A.screencap("B-read")
    time.sleep(4)

    # ── A: العلامة اتغيّرت؟ ────────────────────────────────────────────
    dev(DEV_A)
    time.sleep(6)
    A.screencap("A-after-read")
    b2 = bubble_of(text, "A-bubble-after")
    if not b2:
        A.fail(where, "الفقاعة اختفت بعد القراءة")
        return
    after = tick_hash(b2, "A-after-read-tick")
    A.log("tick hash after:", after)

    if before is None or after is None:
        A.fail(where, "مش قادر أقصّ ركن العلامة (ffmpeg؟)")
    elif before == after:
        A.fail(where, "التيك ما اتغيّرش بعد قراءة الطرف التاني — العلامة عالقة")
    else:
        A.ok(where)
    A.log("=== tick demo end", A.FAILS)


if __name__ == "__main__":
    main()
    # كود الخروج من نتيجة السيناريو — مش من «الكود خلص».
    # قبل كده السيناريو كان بيطبع RESULT FAIL والوظيفة تطلع success،
    # وأي بوابة إصدار مبنية على الـworkflow ده كانت هتعدّي على فشل حقيقي.
    # ٢ = INCONCLUSIVE (مفيش شجرة UI)، ١ = فشل حقيقي، ٠ = نجاح.
    if A.INCONCLUSIVE:
        sys.exit(2)
    sys.exit(1 if A.FAILS else 0)
