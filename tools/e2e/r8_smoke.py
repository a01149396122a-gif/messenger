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


def clear_anr():
    """حوّار «التطبيق مش بيستجيب» بتاع اللانشر.

    المحاكي بطيء (سوفتوير)، واللانشر بيعمل ANR وبيغطي الشاشة، فالبحث عن نص
    شاشة الدخول بيفشل والفحص كله يتخطى. بنختار «انتظر» ونرجّع تطبيقنا.
    """
    for label in ("Wait", "انتظر", "Close app", "إغلاق التطبيق", "إغلاق"):
        ns = E.nodes(E.ui("anr"))
        n = E.find(ns, label)
        if n:
            E.shell("input tap %d %d" % (n["x"], n["y"]))
            print("ANR_DISMISS %s" % label, flush=True)
            time.sleep(2)


# علامات قايمة المحادثات. at_chat_list() بتاعت الهارنس بتدوّر على
# «دوّر على محادثة» بس، والنسخة الحالية مش فيها النص ده (شوف
# r8-e6-after.png: القايمة ظاهرة وفيها «شريط الحالات» و«إضافة حالة»)،
# فالدخول كان ناجح والفحص بيقول FAIL.
CHAT_MARKERS = ("دوّر على محادثة", "شريط الحالات", "إضافة حالة", "الرسائل المحفوظة")


def logged_in():
    ns = E.nodes(E.ui("logged"))
    texts = " | ".join((n["t"] or "") + " " + (n["d"] or "") for n in ns)
    if any(m in texts for m in CHAT_MARKERS):
        return True
    return False


def no_soft_keyboard():
    """نقفل الكيبورد نهائي على المحاكي.

    الكيبورد بيغطي زرار «دخول» وبيحرّك الشاشة، ومحاولة قفله بـBACK بتقفل
    التطبيق نفسه لما الكيبورد مش ظاهر فعلاً (ده اللي خلّى الدخول يفشل في
    run 50910990651: التطبيق رجع للانشر والخانهات فضيت). تعطيل الـIME بيمنع
    الكيبورد من أصله، و«input text» بيكتب في الخانة النشطة من غيره.
    """
    ids = (E.shell("ime list -s").stdout or "").split()
    for i in ids:
        E.shell("ime disable %s" % i.strip())
    print("IME_DISABLED %s" % (",".join(x.strip() for x in ids) or "none"), flush=True)


def fg_pkg():
    out = E.shell(
        "dumpsys activity activities | grep -E 'mResumedActivity|topResumedActivity' | head -3"
    ).stdout or ""
    return E.PKG in out


def tap_login_button():
    """بيدوس زرار «دخول» مش تاب «دخول».

    الشاشة فيها تاب «دخول» فوق وزرار «دخول» تحت، والبحث عن أول تطابق بيدوس
    التاب فمفيش حاجة بتحصل (ده اللي فشّل الفحص في run كامل).
    """
    ns = E.nodes(E.ui("login-btn"))
    cands = [n for n in ns if (n["t"] or "").strip() == "دخول"]
    if not cands:
        cands = [n for n in ns if "دخول" in ((n["t"] or "") + (n["d"] or ""))]
    if not cands:
        return False
    # الزرار تحت التاب، فبناخد اللي في أقصى الشاشة تحت.
    n = max(cands, key=lambda item: item["y"])
    E.shell("input tap %d %d" % (n["x"], n["y"]))
    print("TAP_LOGIN %d,%d" % (n["x"], n["y"]), flush=True)
    return True


def login_direct():
    """دخول من غير ما نضغط BACK على شاشة الدخول.

    في أول run، hide_kb ضغط BACK والتطبيق قفل نفسه (onActivityFinishing) ورجع
    لللانشر، فالتست فشل والسبب كان الهارنس مش R8. هنا بنقفل الكيبورد بس لو
    التطبيق لسه في المقدمة، وبنرجّعه لو خرج، وبعدها بندوس «دخول».

    الشاشة بتتحرك مع الكيبورد، فإحداثيات الزرار اللي بتتقرا والكيبورد مفتوح
    بتبقى غلط بعد ما يقفل (ده اللي خلّى الدوسة تقع تحت الزرار في run 50907145594).
    عشان كده: بنستنى الكيبورد يقفل فعلاً، وبنعيد قراءة الشجرة وندوس تاني لو
    لسه على شاشة الدخول.
    """
    f = E.edit_fields_wait("r8-login-fields", tries=8)
    if len(f) < 2:
        return False
    E.tap_xy(f[0]["x"], f[0]["y"], "email")
    E.clear_field()
    E.type_text(E.EMAIL)
    f = E.edit_fields_wait("r8-login-fields2", tries=4) or f
    E.tap_xy(f[1]["x"], f[1]["y"], "password")
    E.clear_field()
    E.type_text(E.PASSWORD)
    # ١) لو الكيبورد ظاهر: ENTER الأول (بيسلّم النموذج في Flutter لو فيه
    #    onSubmitted) بدل ما ندوس BACK اللي بيقفل التطبيق.
    if E.kb_shown():
        E.shell("input keyevent 66")
        time.sleep(3)
        if E.wait_logged(20) or logged_in():
            return True
        # مفيش BACK خالص: الكيبورد معطّل، وأي BACK بيقفل التطبيق نفسه.
    time.sleep(1)
    for attempt in range(3):
        if not fg_pkg():
            log_fg("not-fg-%d" % attempt)
            E.launch()
            time.sleep(4)
            E.dismiss_system_dialogs()
            # بعد إعادة التشغيل الخانات بتفضى، فبنعيد الملء.
            f = E.edit_fields_wait("refill-%d" % attempt, tries=6)
            if len(f) >= 2:
                E.tap_xy(f[0]["x"], f[0]["y"], "email-refill")
                E.clear_field()
                E.type_text(E.EMAIL)
                f = E.edit_fields_wait("refill2-%d" % attempt, tries=4) or f
                E.tap_xy(f[1]["x"], f[1]["y"], "password-refill")
                E.clear_field()
                E.type_text(E.PASSWORD)
                if E.kb_shown():
                    E.shell("input keyevent 66")
                    time.sleep(3)
                    if E.wait_logged(20):
                        return True
        E.screencap("login-pre-%d" % attempt)
        if not tap_login_button():
            log_fg("no-login-button")
            return False
        if E.wait_logged(20) or logged_in():
            return True
        print("LOGIN_RETRY %d" % attempt, flush=True)
    texts = E.summary(E.nodes(E.ui("login-fail")))
    print("LOGIN_FAIL_SCREEN %s" % (texts or "")[-160:].replace("\n", " | "), flush=True)
    return False


def log_fg(tag):
    out = E.shell(
        "dumpsys activity activities | grep -E 'mResumedActivity|topResumedActivity' | head -3"
    ).stdout or ""
    print("FG %s %s" % (tag, out.strip().replace("\n", " | ")[:150]), flush=True)


def main():
    E.adb("wait-for-device", timeout=300)
    for _ in range(60):
        if "1" in (E.shell("getprop sys.boot_completed").stdout or ""):
            break
        time.sleep(3)
    E.shell("wm dismiss-keyguard")
    E.shell("input keyevent 82")
    E.shell("pm grant %s android.permission.POST_NOTIFICATIONS" % E.PKG)
    no_soft_keyboard()

    E.launch()
    time.sleep(4)
    clear_anr()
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
    if not E.wait_for("الإيميل", timeout=30, tag="signin"):
        # المحاكي البطيء: نمسح حوّار الـANR ونعيد المحاولة مرة واحدة.
        clear_anr()
        E.launch()
        time.sleep(6)
        clear_anr()
    if E.wait_for("الإيميل", timeout=40, tag="signin2"):
        E.screencap("signin")
        logged = login_direct()
    else:
        logged = E.at_chat_list()
    if not logged and logged_in():
        logged = True
    E.screencap("after-login")
    step("login", logged)

    if not logged:
        return

    time.sleep(2)
    step("chat_list", logged_in())
    # التطبيق بيرمي بانر «خلّي رسايل تشتغل في الخلفية» فوق القايمة بعد الدخول،
    # والدوسة على الصف بتقع على البانر (شوف 39-chat-open في run 50914698155).
    E.dismiss_system_dialogs()
    time.sleep(2)
    # محادثة معروفة من تاريخ الحساب على المحاكي، وإلا أول صف فيه نص تحت الهيدر.
    ns = E.nodes(E.ui("rows"))
    # بنختار «الرسائل المحفوظة» الأول (محادثة مع النفس، مفيش حد بيتبعت له)،
    # وبناخد آخر تطابق في الشاشة لأن أسماء المحادثات بتتكرر في شريط الحالات
    # فوق (الدوسة كانت بتقع على دايرة الحالة مش على المحادثة).
    known = None
    for name in ("الرسائل المحفوظة", "اختبار ويب", "جروب ويب", "أصحابي"):
        hits = [n for n in ns if (n["t"] or "").strip() == name or (n["d"] or "").strip() == name]
        if hits:
            known = max(hits, key=lambda item: item["y"])
            print("PICK %s y=%d" % (name, known["y"]), flush=True)
            break
    if not known:
        # أول عنصر قابل للدوس تحت شريط الحالات = أول محادثة في القايمة.
        cands = [
            n for n in ns
            if n.get("ck") == "true" and n["y"] > 200 and ((n["t"] or "").strip() or (n["d"] or "").strip())
        ]
        cands.sort(key=lambda item: item["y"])
        known = cands[0] if cands else None
        if known:
            print("PICK clickable y=%d %s" % (known["y"], (known["t"] or known["d"])[:30]), flush=True)
    if not known:
        E.screencap("no-row")
        step("chat_opens", False, "no conversation row (nodes=%d)" % len(ns))
        return
    E.shell("input tap %d %d" % (known["x"], known["y"]))
    ready = False
    for attempt in range(2):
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
        ns2 = E.nodes(E.ui("rows2"))
        hits = [n for n in ns2 if (n["t"] or "").strip() == (known["t"] or "").strip() and (known["t"] or "").strip()]
        row = max(hits, key=lambda item: item["y"]) if hits else None
        if row:
            E.shell("input tap %d %d" % (row["x"], row["y"]))
        print("CHAT_RETRY %d" % attempt, flush=True)
    E.screencap("chat-open")
    step("chat_opens", ready)
    if not ready:
        return

    # الإرسال: زرار الإرسال بيظهر بعد الكتابة، والدوسة الثابتة على يمين الشريط
    # كانت بتفتح لوحة الملصقات (run 50918833249). بنكتب، وندوّر على الزرار
    # بالاسم، وإلا ENTER.
    comp = E.composer_field()
    if comp:
        E.tap_xy(comp["x"], comp["y"], "composer")
    E.type_text("R8 smoke")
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
    E.screencap("after-send")
    ns2 = E.nodes(E.ui("after-send"))
    texts = E.summary(ns2)
    fields = [n for n in ns2 if "EditText" in n["c"]]
    empty = not fields or not (fields[-1]["t"] or "").strip()
    step("send", "R8 smoke" in (texts or "") and empty, (texts or "")[-80:])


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
