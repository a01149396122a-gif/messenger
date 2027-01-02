#!/usr/bin/env python3
"""E2E على محاكي أندرويد حقيقي: ضغطات adb + لقطة لكل خطوة + فيديو.

كل خطوة بتتسجل في e2e-artifacts/ (لقطات PNG، شجرة العناصر XML، log.txt، فيديو).
مفيش فشل بيكسر السكريبت كله: كل سيناريو معزول وبيتصوّر حتى لو اللي قبله وقع.
"""
import base64
import json
import os
import re
import shlex
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

OUT = os.environ.get("E2E_OUT", "e2e-artifacts")
EMAIL = os.environ.get("E2E_EMAIL") or "e2e.android@example.com"
PASSWORD = os.environ.get("E2E_PASSWORD") or "E2ePass!2026"
PEER_EMAIL = os.environ.get("E2E_PEER_EMAIL") or "e2e.peer@example.com"
PEER_PASSWORD = os.environ.get("E2E_PEER_PASSWORD") or PASSWORD
INVITE = (os.environ.get("E2E_INVITE") or "").strip().upper()
MODE = os.environ.get("E2E_MODE") or "all"
PKG = "com.abdullah.messenger"
ME_USER = os.environ.get("E2E_USERNAME") or "e2e_android"
PEER_USER = os.environ.get("E2E_PEER_USERNAME") or "e2e_peer"
ME_NAME = "E2E Android"
PEER_NAME = "E2E Peer"
VIDEO_EMAIL = os.environ.get("E2E_VIDEO_EMAIL") or EMAIL
VIDEO_PASSWORD = os.environ.get("E2E_VIDEO_PASSWORD") or PASSWORD
VIDEO_USER = os.environ.get("E2E_VIDEO_USER") or ME_USER

os.makedirs(OUT, exist_ok=True)
LOG = open(os.path.join(OUT, "log.txt"), "a", buffering=1)
N = 0
FAILS = []
INCONCLUSIVE = []


def log(*a):
    s = " ".join(str(x) for x in a)
    print(s, flush=True)
    LOG.write(s + "\n")


def fail(where, why):
    FAILS.append((where, why))
    log(f"RESULT FAIL [{where}] {why}")


def ok(where):
    log(f"RESULT PASS [{where}]")


def inconclusive(where, why):
    """نتيجة مش مبنية على شجرة UI موجودة — مش FAIL ومش PASS.

    ليه: رن 52949757065 طبع «الكتابة ولا التسجيل ولا الملصق وصلوا» بعد ما
    المحاكي اختفى (`error: device 'emulator-5554' not found`) و`uiautomator
    dump failed` ٥ مرات. النتيجة دي بتخلّي حد يصلّح حاجة مش موجودة، وده أسوأ
    من الفشل نفسه. أي نتيجة من غير شجرة = INCONCLUSIVE.
    """
    INCONCLUSIVE.append((where, why))
    log(f"RESULT INCONCLUSIVE [{where}] {why}")


def device_alive():
    """الجهاز لسه موجود ومتصل؟ `adb get-state` بيرجّع `device`."""
    r = adb("get-state", timeout=20)
    return "device" in (r.stdout or "")


def ui_or_inconclusive(tag="ui"):
    """شجرة الـUI أو None — وبيسجل INCONCLUSIVE لو السبب فقدان الجهاز."""
    path = ui(tag)
    if path is None and not device_alive():
        log("WARN الجهاز مش موجود — القياس ملوش معنى")
    return path


# ---------- adb ----------
# **سيريال افتراضي لكل نداء.** مع محاكيين شغالين (mode=tick/call) أي أمر `adb`
# من غير `-s` بيرجع `error: more than one device/emulator`، فـ`get-state`
# بترجع فاضية و`device_alive()` تقول مفيش جهاز — والسيناريو يطلع
# «INCONCLUSIVE: مفيش جهاز متصل» وهو متصل وشغال. الرن 53244602161 وقع كده
# بعد ما الاتنين أقلعوا و`adb devices` كانت بتشوفهم.
DEVICE = (os.environ.get("E2E_DEVICE") or os.environ.get("DEV_A") or "").strip()
_BARE = ("devices", "start-server", "kill-server")


def adb(*args, timeout=180):
    cmd = ["adb"]
    # **`ANDROID_SERIAL` بيغلب.** السيناريو بيبدّل الجهاز بـ`dev(serial)` اللي
    # بيحط `ANDROID_SERIAL` في البيئة، و`adb` بيحترمه لوحده. لو حطينا `-s`
    # كمان، كل الأوامر تروح على جهاز واحد مهما بدّلت — ده اللي حصل في
    # 53249040812: تسجيل B اتنفّذ على A، وبعدين A لقى نفسه داخل بحساب B
    # («ده اسمك انت») والسيناريو وقف.
    if (not os.environ.get("ANDROID_SERIAL") and DEVICE
            and (not args or args[0] not in _BARE)):
        cmd += ["-s", DEVICE]
    cmd += list(args)
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        log("WARN adb timeout", args)
        return subprocess.CompletedProcess(args, 1, "", "timeout")


def shell(cmd, timeout=180):
    return adb("shell", cmd, timeout=timeout)


def screencap(name):
    global N
    N += 1
    p = f"{OUT}/{N:02d}-{name}.png"
    with open(p, "wb") as f:
        try:
            subprocess.run(["adb", "exec-out", "screencap", "-p"], stdout=f, timeout=120)
        except subprocess.TimeoutExpired:
            log("WARN screencap timeout")
    log("SCREENSHOT", p)
    return p


def ui(tag="ui"):
    """uiautomator dump محلي. بيرجّع مسار XML أو None."""
    for _ in range(5):
        r = shell("uiautomator dump /sdcard/ui.xml", timeout=90)
        if "dumped" in (r.stdout + r.stderr).lower():
            global N
            N += 1
            local = f"{OUT}/{N:02d}-{tag}.xml"
            adb("pull", "/sdcard/ui.xml", local, timeout=90)
            return local
        time.sleep(1.5)
    log("WARN uiautomator dump failed")
    return None


def nodes(path):
    out = []
    if not path or not os.path.exists(path):
        return out
    try:
        root = ET.parse(path).getroot()
    except Exception as e:  # noqa: BLE001
        log("WARN xml parse", e)
        return out
    for n in root.iter("node"):
        m = re.match(r"\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]", n.get("bounds") or "")
        if not m:
            continue
        x1, y1, x2, y2 = map(int, m.groups())
        out.append(
            {
                "t": n.get("text") or "",
                "d": n.get("content-desc") or "",
                "c": n.get("class") or "",
                "x": (x1 + x2) // 2,
                "y": (y1 + y2) // 2,
                "y1": y1,
                "x1": x1,
                "x2": x2,
                "y2": y2,
                "clickable": (n.get("clickable") or "") == "true",
                "focused": (n.get("focused") or "") == "true",
                "area": max(0, x2 - x1) * max(0, y2 - y1),
            }
        )
    return out


def find(ns, needle):
    """Exact label first, substring only as a fallback.

    "دخول" is a substring of "الدخول بجوجل", and picking the Google button by
    substring is how the sign-in flow ended up on a Google Accounts page.

    وبين أكتر من عنصر بنفس الاسم بنختار **الزرار الحقيقي**: الأولوية
    للعناصر القابلة للدوس، وبعدها الأكبر مساحة. شاشة الدخول فيها تاب
    «إنشاء حساب» / «دخول» فوق وزرار «إنشاء حساب» / «دخول» تحت بنفس
    الاسم بالحرف، و«أول تطابق» كان بيختار التاب — فالدوسة كانت بتبدّل
    التاب بدل ما تبعت الفورم (رن 52782103919: التاب [118,568][530,694]
    اتاختار بدل الزرار [108,1817][972,1943]).
    """
    exact = [n for n in ns if n["t"] == needle or n["d"] == needle]
    if exact:
        clickable = [n for n in exact if n.get("clickable")]
        pool = clickable or exact
        return sorted(pool, key=lambda n: -n.get("area", 0))[0]
    for n in ns:
        if needle in n["t"] or needle in n["d"]:
            return n
    return None


def has(needle, tag="chk"):
    return find(nodes(ui(tag)), needle) is not None


def summary(ns):
    return " | ".join(
        (n["t"] or n["d"])[:40] for n in ns if (n["t"] or n["d"])
    )[:900]


def wait_for(needle, timeout=25, tag="wait"):
    t0 = time.time()
    while time.time() - t0 < timeout:
        ns = nodes(ui(tag))
        if find(ns, needle):
            log(f'SEEN "{needle}"')
            return True
        time.sleep(1.5)
    log(f'MISS "{needle}" after {timeout}s; screen: {summary(nodes(ui("miss")))}')
    return False


def tap(needle, timeout=25, label=""):
    t0 = time.time()
    while time.time() - t0 < timeout:
        ns = nodes(ui("tap"))
        n = find(ns, needle)
        if n:
            shell(f"input tap {n['x']} {n['y']}")
            log(f'TAP "{needle}" @ {n["x"]},{n["y"]}')
            global _kb_open
            _kb_open = False
            time.sleep(1.5)
            return True
        time.sleep(1.5)
    log(f'FAIL TAP "{needle}" not on screen: {summary(nodes(ui("tapfail")))}')
    screencap("tapfail-" + (label or re.sub(r"\W+", "_", needle)[:20]))
    return False


def wait_chat_open(timeout=30, tag="atchat"):
    """واقفين جوه محادثة؟

    الهارنس كان بيدوّر على «اكتب رسالة» — وهو نص الـhint القديم للكومبوزر.
    الشجرة الحالية بتعرض «خيارات المحادثة» و«تسجيل صوتي» و«مرفقات»،
    والـhint مش موجود خالص (رن 52820636348: المحادثة فتحت فعلًا بعد الدوس
    على «ابدأ المحادثة» والدالة قالت مش فاتحة).
    """
    t0 = time.time()
    while time.time() - t0 < timeout:
        ns = nodes(ui(tag))
        for want in ("اكتب رسالة", "خيارات المحادثة", "تسجيل صوتي", "مرفقات"):
            if find(ns, want) is not None:
                return True
        time.sleep(1.5)
    return False


def tap_start_chat(timeout=10, label="open"):
    """زر بدء المحادثة بعد اختيار الشخص.

    الاسم في التطبيق **«ابدأ المحادثة»** (21-newchat-typed.xml في رن
    52810242270)، والهارنس كان بيدوّر على «افتح» — فالسيناريو كان بيقول
    «مش لاقي الزرار» والمحادثة كانت جاهزة للفتح. «افتح» سايبة كاحتياط
    لو الاسم رجع لشكله القديم.
    """
    if tap("ابدأ المحادثة", timeout=timeout, label=label):
        return True
    return tap("افتح", timeout=5, label=label)


def tap_xy(x, y, why=""):
    shell(f"input tap {x} {y}")
    log(f"TAP_XY {x},{y} {why}")
    time.sleep(1.2)


def type_text(s):
    """كتابة نص في الحقل اللي عليه الفوكس — **حرف حرف**.

    تاريخ المحاولات (كلها موثّقة برن):
    - `input text 'tick e2e 123'` مرة واحدة: `input` بياخد أول كلمة بس.
    - `%s` مكان المسافة: الحقل فضل فاضي (رن 52830748545).
    - كلمة كلمة + KEYCODE_SPACE: **أول حرف بس اللي بيوصل**. رن 52838794663:
      المطلوب `tick e2e 1798665338`، والحقل فيه `t` في المحاولة الأولى وفاضي
      في التانيتين (الأدلة: 62-composer-typed0.xml فيه text="t"،
      65/68-composer-typed1/2.xml فيهم text="").
    - الحل: حرف حرف بفاصل صغير. الحرف الواحد هو الحالة الوحيدة المثبتة إنها
      بتوصل، فبنبني عليها بدل ما نفترض إن الدفعة بتوصل.
    """
    global _kb_open
    for ch in s:
        if ch == " ":
            shell("input keyevent KEYCODE_SPACE")
        else:
            shell("input text " + shlex.quote(ch))
        time.sleep(0.12)
    _kb_open = True
    time.sleep(0.6)


def type_and_verify(s, tries=3, tag="type"):
    """بيكتب ويتأكد إن النص ظهر فعلًا قبل ما نكمل.

    الكتابة من غير تحقق بتخلي الفحص يكمل على حقل فاضي أو نص ناقص، والفشل
    بيظهر بعدين في مكان تاني خالص.
    """
    for i in range(tries):
        type_text(s)
        time.sleep(1.5)
        if wait_for(s, timeout=6, tag="%s-typed%d" % (tag, i)):
            return True
        log("type_and_verify: النص مش ظاهر (محاولة %d)" % (i + 1))
        clear_field()
        # إعادة الفوكس بعد المسح: ٦٠ DEL ممكن تقفل الكيبورد، والكتابة بعدها
        # بتروح في الهوا (رن 52838794663: محاولتين كتبوا صفر حرف).
        tap("composer", timeout=5, label="refocus")
    return False


def clear_field():
    shell("input keyevent KEYCODE_MOVE_END")
    for _ in range(60):
        shell("input keyevent KEYCODE_DEL")
    time.sleep(0.4)


def edit_fields(tag="fields"):
    ns = nodes(ui(tag))
    return sorted([n for n in ns if "EditText" in n["c"]], key=lambda n: (n["y1"], n["x1"]))


def edit_fields_wait(tag="fields", tries=8):
    """Re-read the tree until text fields show up.

    Right after the keyboard closes the dump can land mid-transition with no
    EditText nodes at all, so a single scan is not enough.
    """
    for i in range(tries):
        f = edit_fields(tag)
        if f:
            return f
        time.sleep(1.0)
    return []


def fill(index, value, fields=None):
    f = fields if fields is not None else edit_fields()
    if index >= len(f):
        log(f"FAIL fill index {index}: only {len(f)} fields")
        return False
    tap_xy(f[index]["x"], f[index]["y"], f"field{index}")
    clear_field()
    type_text(value)
    return True


def enter_new_chat_user(user, tag="newchat"):
    """يكتب اسم المستخدم في شيت «إضافة شخص» وبيتأكد إن النص وصل.

    الحقل مش دايماً بيظهر كـ`EditText`، و`input text` بيتوه لو الكيبورد
    لسه ما اتصلش أو لو حوار نظام («مش دلوقتي») سرق الفوكس. الكتابة كانت
    بتنجح في رن وتفشل في التاني (52810242270 نجحت، 52813836239 فشلت).

    فبنعيد المحاولة لحد ٤ مرات، وبنقرا الشجرة قبل كل محاولة، وبنقفل حوارات
    النظام الأول، وبنستنى الفوكس. الحكم: النص ظهر في الشجرة ولا لأ.
    """
    for attempt in range(4):
        dismiss_system_dialogs()
        f = edit_fields("%s-%d" % (tag, attempt))
        target = next((n for n in f if n.get("focused")), None)
        if target is None and f:
            tap_xy(f[0]["x"], f[0]["y"], "%s-field%d" % (tag, attempt))
            time.sleep(1.2)
        time.sleep(1.5)
        type_text(user)
        time.sleep(2.0)
        if wait_for(user, timeout=6, tag="%s-typed%d" % (tag, attempt)):
            return
        log("enter_new_chat_user: النص مش ظاهر (محاولة %d)" % (attempt + 1))


def fill_all(values, tag=""):
    """Fill the visible EditTexts in order, re-reading the tree before each tap.

    The keyboard shifts the layout, so coordinates captured before a tap go
    stale: hide the keyboard, re-scan, then tap. Never reuse old bounds.
    """
    done = []
    for i, v in enumerate(values):
        if i > 0:
            hide_kb()
            time.sleep(0.6)
        f = edit_fields_wait(tag or "fields")
        if i >= len(f):
            fail(tag or "fill", "حقل رقم %d مش موجود (%d حقول)" % (i, len(f)))
            return False
        tap_xy(f[i]["x"], f[i]["y"], "%s-field%d" % (tag, i))
        clear_field()
        type_text(v)
        done.append(i)
    hide_kb()
    time.sleep(0.6)
    shown = [n["t"] for n in edit_fields_wait(tag or "fields", tries=3)]
    log("filled", tag, "->", ["***" if len(t) > 20 else t for t in shown])
    return True


def kb_shown():
    """الكيبورد ظاهر فعلًا؟

    `mInputShown` بيتأخر عن الأنيميشن وبيفضل true بعد ما الكيبورد يقفل،
    فـhide_kb كان بيبعت BACK والتطبيق مش محتاجه → الهوم → relaunch
    بفورم فاضي (رن 52782103919). `mImeWindowVis` بيتحدّث مع نافذة الـIME
    نفسها: البت 0x1 = ظاهرة.
    """
    out = shell("dumpsys input_method").stdout or ""
    m = re.search(r"mImeWindowVis=0x([0-9a-fA-F]+)", out)
    if m:
        return bool(int(m.group(1), 16) & 0x1)
    return ("mInputShown=true" in out) or ("mIsInputViewShown=true" in out)


APP_ID = "com.abdullah.messenger"


def foreground_package():
    """اسم الباكدج اللي في المقدمة دلوقتي (أو None)."""
    out = shell("dumpsys activity activities").stdout or ""
    for line in out.splitlines():
        if "mResumedActivity" in line or "topResumedActivity" in line:
            m = re.search(r"([a-zA-Z0-9_.]+)/[a-zA-Z0-9_.]+", line)
            if m:
                return m.group(1)
    return None


def relaunch_app():
    """يرجّع التطبيق للمقدمة بعد ما اتحرك بره."""
    shell("monkey -p %s -c android.intent.category.LAUNCHER 1" % APP_ID)
    time.sleep(3.0)


_kb_open = False


def hide_kb():
    """يقفل الكيبورد من غير ما يقفل التطبيق.

    `mInputShown` في `dumpsys input_method` بيفضل true بعد ما الكيبورد يقفل
    فعليًا (بيتأخر عن الأنيميشن). فـBACK كان بيوصل والتطبيق مش محتاجه،
    وبيتفسّر كـ«اخرج» → الشاشة الرئيسية. ده اللي حصل في رن 52716104482:
    الحقول اتملّت، وبعدين التطبيق راح للهوم والتست ما لقاش زرار «دخول».

    فبعد كل BACK بنتأكد مين في المقدمة، ولو التطبيق مش هو، بنرجّعه.
    """
    # كل الاعتماد على `dumpsys` فشل: `mInputShown` و`mImeWindowVis` الاتنين
    # بيفضلوا true بعد ما الكيبورد يقفل، فـBACK بيروح للتطبيق → الهوم →
    # relaunch بفورم فاضي. حصل تلات مرات (52782103919 · 52786115215 ·
    # 52790044600) واللوج ساعتها: «hide_kb: التطبيق اتحرك بره
    # (nexuslauncher)» بعد الملء مباشرة.
    #
    # فبنتبع الحالة بنفسنا: الكيبورد مفتوح بس بعد كتابة فعلية. أي
    # hide_kb من غير كتابة قبلها مش بتبعت حاجة.
    global _kb_open
    if not _kb_open:
        return
    shell("input keyevent 4")
    _kb_open = False
    time.sleep(1.0)
    fg = foreground_package()
    if fg != APP_ID:
        log("hide_kb: التطبيق اتحرك بره (%s) — برجّعه" % fg)
        relaunch_app()


def back():
    shell("input keyevent 4")
    time.sleep(1.5)


def ensure_ime():
    """يتأكد إن فيه كيبورد مفعّل قبل أي كتابة.

    `input text` بيدخل الحروف عن طريق الـIME. على محاكي CI نضيف، ممكن
    `default_input_method` يبقى `null` — وساعتها `input text` مش بتكتب
    حرف واحد مهما كانت الصيغة، والحقل يفضل `text=""` وهو focused.
    ده بيفسّر فشل الكتابة في 52827996396 و52830748545 من غير أي علاقة
    بكود التطبيق.
    """
    cur = (shell("settings get secure default_input_method").stdout or "").strip()
    log("IME current:", cur or "(فاضي)")
    if cur and cur != "null":
        return True
    listing = (shell("ime list -a -s").stdout or "").strip().split()
    if not listing:
        log("IME: مفيش كيبورد متسجل خالص")
        return False
    # LatinIME الأول: هو اللي بيدعم `input text` على كل الصور تقريبًا. أي
    # IME تاني (زي voice أو clipboard) ممكن يتسجل وميكتبش حرف.
    ime = next((i for i in listing if "inputmethod.latin" in i), listing[0])
    shell(f"ime enable {ime}")
    shell(f"ime set {ime}")
    time.sleep(1.5)
    now = (shell("settings get secure default_input_method").stdout or "").strip()
    log("IME after set:", now or "(فاضي)", "->", ime)
    return bool(now and now != "null")


def launch():
    ensure_ime()
    shell(f"am force-stop {PKG}")
    shell(f"monkey -p {PKG} -c android.intent.category.LAUNCHER 1")
    time.sleep(6)
    # أول تشغيل بيسأل عن إذن الإشعارات، والحوار بيغطّي شاشة الدخول. لو ما
    # اتقفلش، البحث عن «الإيميل» بيفشل والسيناريو يقول «شاشة الدخول مش ظاهرة»
    # وهو مش عيب تطبيق. الرن 53245877246: الجهاز B عدّى وA وقف على الحوار.
    dismiss_system_dialogs()


def dismiss_system_dialogs():
    for label in ("السماح", "Allow", "مش دلوقتي", "Not now", "موافق", "OK"):
        ns = nodes(ui("dlg"))
        n = find(ns, label)
        if n:
            shell(f"input tap {n['x']} {n['y']}")
            log(f"DISMISS {label}")
            time.sleep(1.5)


def screen_size():
    r = shell("wm size")
    m = re.search(r"(\d+)x(\d+)", r.stdout or "")
    return (int(m.group(1)), int(m.group(2))) if m else (1080, 2400)


def composer_field():
    f = edit_fields()
    return f[-1] if f else None


def tap_send():
    """زر الإرسال/المايك في RTL على **الشمال**، مش اليمين.

    كان بيدوس على `w - 60` — وفي RTL ده مكان زر الملصقات، فبدل ما يبعت
    الرسالة كان بيفتح لوحة الملصقات (رن 52824921043: الشاشة الأخيرة كلها
    «ملصق ١ من ١٦٠»).
    """
    f = composer_field()
    if not f:
        return False
    tap_xy(60, f["y"], "send")
    time.sleep(1.5)
    return True


def tap_attach():
    f = composer_field()
    if not f:
        return False
    tap_xy(50, f["y"], "attach")
    time.sleep(1.5)
    return True


def tap_fab():
    """زر «محادثة جديدة» في القايمة.

    في RTL الزر على **الشمال**، والاختيار الهندسي القديم كان بياخد يمين
    الشاشة فوقع على تاب «الدردشات» (رن 52797863858) — الشيت مكانش بيفتح
    والسيناريو قال «A could not open chat with B».
    """
    ns = nodes(ui("fab"))
    w, h = screen_size()
    named = [
        n
        for n in ns
        if (n["t"] == "محادثة جديدة" or n["d"] == "محادثة جديدة")
        and n["y"] > h * 0.65
    ]
    if named:
        n = sorted(named, key=lambda c: -c["y"])[0]
        tap_xy(n["x"], n["y"], "fab")
        return True
    cands = [
        n
        for n in ns
        if n["y"] > h * 0.65 and (n["x"] < w * 0.35 or n["x"] > w * 0.65)
    ]
    if not cands:
        return False
    n = sorted(cands, key=lambda c: -c["y"])[0]
    tap_xy(n["x"], n["y"], "fab")
    return True


TINY_JPEG_B64 = (
    "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAUDBAQEAwUEBAQFBQUGBwwIBwcHBw8LCwkMEQ8SEhEPERETFhwXExQa"
    "FRERGCEYGh0dHx8fExciJCIeJBweHx7/2wBDAQUFBQcGBw4ICA4eFBEUHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4e"
    "Hh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh7/wAARCAUAAtADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAA"
    "AAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAk"
    "M2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKT"
    "lJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QA"
    "HwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdh"
    "cRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hp"
    "anN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk"
    "5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD7LooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiig"
    "AooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKK"
    "KKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiig"
    "AooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKK"
    "KKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiig"
    "AooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAor4q/4T"
    "Xxl/0Nuvf+DGX/4qj/hNfGX/AENuvf8Agxl/+Kr6f/Vmr/Oj5v8A1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8A"
    "hNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr"
    "/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9"
    "Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q2"
    "69/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpf"
    "yM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl"
    "/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/"
    "AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+K"
    "v+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8A"
    "hNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr"
    "/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9"
    "Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q2"
    "69/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpf"
    "yM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl"
    "/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/"
    "AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+K"
    "v+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8A"
    "hNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr"
    "/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9"
    "Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q2"
    "69/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpf"
    "yM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl"
    "/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/"
    "AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+K"
    "v+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8A"
    "hNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr"
    "/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9"
    "Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q2"
    "69/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpf"
    "yM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl"
    "/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/"
    "AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+K"
    "v+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyMwaKKK+xPkQooooAKKKKACiiigAoooo"
    "AKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACi"
    "iigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAoooo"
    "AKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACi"
    "iigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAoooo"
    "AKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACi"
    "iigAooooAKKKKANuiiiv5fP7PCiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAo"
    "oooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAo"
    "oooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKx/Om/56v8A99Gjzpv+er/99Gv0"
    "b/iHOJ/5/R+5n5L/AMRawf8A0Dy+9GxRWP503/PV/wDvo0edN/z1f/vo0f8AEOcT/wA/o/cw/wCItYP/AKB5fejY"
    "orH86b/nq/8A30aPOm/56v8A99Gj/iHOJ/5/R+5h/wARawf/AEDy+9GxRWP503/PV/8Avo0edN/z1f8A76NH/EOc"
    "T/z+j9zD/iLWD/6B5fejYorH86b/AJ6v/wB9Gjzpv+er/wDfRo/4hzif+f0fuYf8Rawf/QPL70bFFY/nTf8APV/+"
    "+jR503/PV/8Avo0f8Q5xP/P6P3MP+ItYP/oHl96Niisfzpv+er/99Gjzpv8Anq//AH0aP+Ic4n/n9H7mH/EWsH/0"
    "Dy+9GxRWP503/PV/++jR503/AD1f/vo0f8Q5xP8Az+j9zD/iLWD/AOgeX3o2KKx/Om/56v8A99Gjzpv+er/99Gj/"
    "AIhzif8An9H7mH/EWsH/ANA8vvRsUVj+dN/z1f8A76NHnTf89X/76NH/ABDnE/8AP6P3MP8AiLWD/wCgeX3o2KKx"
    "/Om/56v/AN9Gjzpv+er/APfRo/4hzif+f0fuYf8AEWsH/wBA8vvRsUVj+dN/z1f/AL6NHnTf89X/AO+jR/xDnE/8"
    "/o/cw/4i1g/+geX3o2KKx/Om/wCer/8AfRo86b/nq/8A30aP+Ic4n/n9H7mH/EWsH/0Dy+9GxRWP503/AD1f/vo0"
    "edN/z1f/AL6NH/EOcT/z+j9zD/iLWD/6B5fejYorH86b/nq//fRo86b/AJ6v/wB9Gj/iHOJ/5/R+5h/xFrB/9A8v"
    "vRsUVj+dN/z1f/vo0edN/wA9X/76NH/EOcT/AM/o/cw/4i1g/wDoHl96Niisfzpv+er/APfRo86b/nq//fRo/wCI"
    "c4n/AJ/R+5h/xFrB/wDQPL70bFFY/nTf89X/AO+jR503/PV/++jR/wAQ5xP/AD+j9zD/AIi1g/8AoHl96Niisfzp"
    "v+er/wDfRo86b/nq/wD30aP+Ic4n/n9H7mH/ABFrB/8AQPL70bFFY/nTf89X/wC+jR503/PV/wDvo0f8Q5xP/P6P"
    "3MP+ItYP/oHl96Niisfzpv8Anq//AH0aPOm/56v/AN9Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+dN/wA9X/76NHnT"
    "f89X/wC+jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/Om/56v/30aPOm/wCer/8AfRo/4hzif+f0fuYf8Rawf/QPL70b"
    "FFY/nTf89X/76NHnTf8APV/++jR/xDnE/wDP6P3MP+ItYP8A6B5fejYorH86b/nq/wD30aPOm/56v/30aP8AiHOJ"
    "/wCf0fuYf8Rawf8A0Dy+9GxRWP503/PV/wDvo0edN/z1f/vo0f8AEOcT/wA/o/cw/wCItYP/AKB5fejYorH86b/n"
    "q/8A30aPOm/56v8A99Gj/iHOJ/5/R+5h/wARawf/AEDy+9GxRWP503/PV/8Avo0edN/z1f8A76NH/EOcT/z+j9zD"
    "/iLWD/6B5fejYorH86b/AJ6v/wB9Gjzpv+er/wDfRo/4hzif+f0fuYf8Rawf/QPL70bFFY/nTf8APV/++jR503/P"
    "V/8Avo0f8Q5xP/P6P3MP+ItYP/oHl96Niisfzpv+er/99Gjzpv8Anq//AH0aP+Ic4n/n9H7mH/EWsH/0Dy+9GxRW"
    "P503/PV/++jR503/AD1f/vo0f8Q5xP8Az+j9zD/iLWD/AOgeX3o2KKx/Om/56v8A99Gjzpv+er/99Gj/AIhzif8A"
    "n9H7mH/EWsH/ANA8vvRsUVj+dN/z1f8A76NHnTf89X/76NH/ABDnE/8AP6P3MP8AiLWD/wCgeX3o2KKx/Om/56v/"
    "AN9Gjzpv+er/APfRo/4hzif+f0fuYf8AEWsH/wBA8vvRsUVj+dN/z1f/AL6NHnTf89X/AO+jR/xDnE/8/o/cw/4i"
    "1g/+geX3o2KKx/Om/wCer/8AfRo86b/nq/8A30aP+Ic4n/n9H7mH/EWsH/0Dy+9GxRWP503/AD1f/vo0edN/z1f/"
    "AL6NH/EOcT/z+j9zD/iLWD/6B5fejYorH86b/nq//fRo86b/AJ6v/wB9Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+d"
    "N/z1f/vo0edN/wA9X/76NH/EOcT/AM/o/cw/4i1g/wDoHl96Niisfzpv+er/APfRo86b/nq//fRo/wCIc4n/AJ/R"
    "+5h/xFrB/wDQPL70bFFY/nTf89X/AO+jR503/PV/++jR/wAQ5xP/AD+j9zD/AIi1g/8AoHl96Niisfzpv+er/wDf"
    "Ro86b/nq/wD30aP+Ic4n/n9H7mH/ABFrB/8AQPL70bFFY/nTf89X/wC+jR503/PV/wDvo0f8Q5xP/P6P3MP+ItYP"
    "/oHl96Niisfzpv8Anq//AH0aPOm/56v/AN9Gj/iHOJ/5/R+5h/xFrB/9A8vvQyiiiv1o/CgooooAKKKKACiiigAo"
    "oooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAo"
    "oooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAo"
    "oooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKAPvOiiivyc/UgooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKAC"
    "iiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooo"
    "oAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKAC"
    "iiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooo"
    "oAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKAC"
    "iiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACivir/hNfGX/Q269/4MZf/iqP"
    "+E18Zf8AQ269/wCDGX/4qvp/9Wav86Pm/wDWSl/Iz7Vor4q/4TXxl/0Nuvf+DGX/AOKo/wCE18Zf9Dbr3/gxl/8A"
    "iqP9Wav86D/WSl/Iz7Vor4q/4TXxl/0Nuvf+DGX/AOKo/wCE18Zf9Dbr3/gxl/8AiqP9Wav86D/WSl/Iz7Vor4q/"
    "4TXxl/0Nuvf+DGX/AOKo/wCE18Zf9Dbr3/gxl/8AiqP9Wav86D/WSl/Iz7Vor4q/4TXxl/0Nuvf+DGX/AOKo/wCE"
    "18Zf9Dbr3/gxl/8AiqP9Wav86D/WSl/Iz7Vor4q/4TXxl/0Nuvf+DGX/AOKo/wCE18Zf9Dbr3/gxl/8AiqP9Wav8"
    "6D/WSl/Iz7Vor4q/4TXxl/0Nuvf+DGX/AOKo/wCE18Zf9Dbr3/gxl/8AiqP9Wav86D/WSl/Iz7Vor4q/4TXxl/0N"
    "uvf+DGX/AOKo/wCE18Zf9Dbr3/gxl/8AiqP9Wav86D/WSl/Iz7Vor4q/4TXxl/0Nuvf+DGX/AOKo/wCE18Zf9Dbr"
    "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"
    "AOKo/wCE18Zf9Dbr3/gxl/8AiqP9Wav86D/WSl/IzBooor7E+RCiiigAooooAKKKKACiiigAooooAKKKKACiiigA"
    "ooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKK"
    "KACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigA"
    "ooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKK"
    "KACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigA"
    "ooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooA26K"
    "KK/l8/s8KKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooA"
    "KKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACii"
    "igAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooA"
    "KKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACii"
    "igAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooA"
    "KKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAorH86b/nq/wD30aPOm/56v/30a/Rv+Ic4n/n9H7mfkv8A"
    "xFrB/wDQPL70bFFY/nTf89X/AO+jR503/PV/++jR/wAQ5xP/AD+j9zD/AIi1g/8AoHl96Niisfzpv+er/wDfRo86"
    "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"
    "r/8AfRo86b/nq/8A30aP+Ic4n/n9H7mH/EWsH/0Dy+9DKKKK/Wj8KCiiigAooooAKKKKACiiigAooooAKKKKACii"
    "igAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooA"
    "KKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACii"
    "igAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooA"
    "KKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACii"
    "igAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooA"
    "+86KKK/Jz9SCiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKK"
    "KKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiig"
    "AooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKK"
    "KKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiig"
    "AooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKK"
    "KKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKK+Kv+E18Zf9Dbr3/gxl/+Ko/4TXxl/wBDbr3/AIMZ"
    "f/iq+n/1Zq/zo+b/ANZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jP"
    "tWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A"
    "4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCK"
    "o/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/h"
    "NfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITX"
    "xl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zo"
    "P9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q26"
    "9/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf"
    "+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jP"
    "tWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A"
    "4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCK"
    "o/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/h"
    "NfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITX"
    "xl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zo"
    "P9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q26"
    "9/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf"
    "+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jP"
    "tWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A"
    "4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCK"
    "o/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/h"
    "NfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITX"
    "xl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zo"
    "P9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q26"
    "9/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf"
    "+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jP"
    "tWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A"
    "4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCK"
    "o/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/h"
    "NfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITX"
    "xl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zo"
    "P9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q26"
    "9/4MZf8A4qj/AITXxl/0Nuvf+DGX/wCKo/1Zq/zoP9ZKX8jPtWivir/hNfGX/Q269/4MZf8A4qj/AITXxl/0Nuvf"
    "+DGX/wCKo/1Zq/zoP9ZKX8jMGiiivsT5EKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACi"
    "iigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAoooo"
    "AKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACi"
    "iigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAoooo"
    "AKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACi"
    "iigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigDbooor+Xz+zwooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAo"
    "oooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAo"
    "oooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAo"
    "oooAKKKKACiiigAooooAKKKKACisfzpv+er/APfRo86b/nq//fRr9G/4hzif+f0fuZ+S/wDEWsH/ANA8vvRsUVj+"
    "dN/z1f8A76NHnTf89X/76NH/ABDnE/8AP6P3MP8AiLWD/wCgeX3o2KKx/Om/56v/AN9Gjzpv+er/APfRo/4hzif+"
    "f0fuYf8AEWsH/wBA8vvRsUVj+dN/z1f/AL6NHnTf89X/AO+jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/Om/wCer/8A"
    "fRo86b/nq/8A30aP+Ic4n/n9H7mH/EWsH/0Dy+9GxRWP503/AD1f/vo0edN/z1f/AL6NH/EOcT/z+j9zD/iLWD/6"
    "B5fejYorH86b/nq//fRo86b/AJ6v/wB9Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+dN/z1f/vo0edN/wA9X/76NH/E"
    "OcT/AM/o/cw/4i1g/wDoHl96Niisfzpv+er/APfRo86b/nq//fRo/wCIc4n/AJ/R+5h/xFrB/wDQPL70bFFY/nTf"
    "89X/AO+jR503/PV/++jR/wAQ5xP/AD+j9zD/AIi1g/8AoHl96Niisfzpv+er/wDfRo86b/nq/wD30aP+Ic4n/n9H"
    "7mH/ABFrB/8AQPL70bFFY/nTf89X/wC+jR503/PV/wDvo0f8Q5xP/P6P3MP+ItYP/oHl96Niisfzpv8Anq//AH0a"
    "POm/56v/AN9Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+dN/wA9X/76NHnTf89X/wC+jR/xDnE/8/o/cw/4i1g/+geX"
    "3o2KKx/Om/56v/30aPOm/wCer/8AfRo/4hzif+f0fuYf8Rawf/QPL70bFFY/nTf89X/76NHnTf8APV/++jR/xDnE"
    "/wDP6P3MP+ItYP8A6B5fejYorH86b/nq/wD30aPOm/56v/30aP8AiHOJ/wCf0fuYf8Rawf8A0Dy+9GxRWP503/PV"
    "/wDvo0edN/z1f/vo0f8AEOcT/wA/o/cw/wCItYP/AKB5fejYorH86b/nq/8A30aPOm/56v8A99Gj/iHOJ/5/R+5h"
    "/wARawf/AEDy+9GxRWP503/PV/8Avo0edN/z1f8A76NH/EOcT/z+j9zD/iLWD/6B5fejYorH86b/AJ6v/wB9Gjzp"
    "v+er/wDfRo/4hzif+f0fuYf8Rawf/QPL70bFFY/nTf8APV/++jR503/PV/8Avo0f8Q5xP/P6P3MP+ItYP/oHl96N"
    "iisfzpv+er/99Gjzpv8Anq//AH0aP+Ic4n/n9H7mH/EWsH/0Dy+9GxRWP503/PV/++jR503/AD1f/vo0f8Q5xP8A"
    "z+j9zD/iLWD/AOgeX3o2KKx/Om/56v8A99Gjzpv+er/99Gj/AIhzif8An9H7mH/EWsH/ANA8vvRsUVj+dN/z1f8A"
    "76NHnTf89X/76NH/ABDnE/8AP6P3MP8AiLWD/wCgeX3o2KKx/Om/56v/AN9Gjzpv+er/APfRo/4hzif+f0fuYf8A"
    "EWsH/wBA8vvRsUVj+dN/z1f/AL6NHnTf89X/AO+jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/Om/wCer/8AfRo86b/n"
    "q/8A30aP+Ic4n/n9H7mH/EWsH/0Dy+9GxRWP503/AD1f/vo0edN/z1f/AL6NH/EOcT/z+j9zD/iLWD/6B5fejYor"
    "H86b/nq//fRo86b/AJ6v/wB9Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+dN/z1f/vo0edN/wA9X/76NH/EOcT/AM/o"
    "/cw/4i1g/wDoHl96Niisfzpv+er/APfRo86b/nq//fRo/wCIc4n/AJ/R+5h/xFrB/wDQPL70bFFY/nTf89X/AO+j"
    "R503/PV/++jR/wAQ5xP/AD+j9zD/AIi1g/8AoHl96Niisfzpv+er/wDfRo86b/nq/wD30aP+Ic4n/n9H7mH/ABFr"
    "B/8AQPL70bFFY/nTf89X/wC+jR503/PV/wDvo0f8Q5xP/P6P3MP+ItYP/oHl96Niisfzpv8Anq//AH0aPOm/56v/"
    "AN9Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+dN/wA9X/76NHnTf89X/wC+jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/O"
    "m/56v/30aPOm/wCer/8AfRo/4hzif+f0fuYf8Rawf/QPL70bFFY/nTf89X/76NHnTf8APV/++jR/xDnE/wDP6P3M"
    "P+ItYP8A6B5fejYorH86b/nq/wD30aPOm/56v/30aP8AiHOJ/wCf0fuYf8Rawf8A0Dy+9GxRWP503/PV/wDvo0ed"
    "N/z1f/vo0f8AEOcT/wA/o/cw/wCItYP/AKB5fejYorH86b/nq/8A30aPOm/56v8A99Gj/iHOJ/5/R+5h/wARawf/"
    "AEDy+9GxRWP503/PV/8Avo0edN/z1f8A76NH/EOcT/z+j9zD/iLWD/6B5fejYorH86b/AJ6v/wB9Gjzpv+er/wDf"
    "Ro/4hzif+f0fuYf8Rawf/QPL70Mooor9aPwoKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAo"
    "oooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAo"
    "oooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigD7zooor8nP1IKKKKAC"
    "iiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooo"
    "oAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKAC"
    "iiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooo"
    "oAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKAC"
    "iiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooo"
    "oAKKKKACiiigAooooAKKKKACiiigAor4q/4TXxl/0Nuvf+DGX/4qj/hNfGX/AENuvf8Agxl/+Kr6f/Vmr/Oj5v8A"
    "1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3"
    "/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4"
    "MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1"
    "aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDi"
    "qP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj"
    "/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E1"
    "8Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfG"
    "X/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/"
    "1kpfyM+1aK+Kv+E18Zf9Dbr3/gxl/wDiqP8AhNfGX/Q269/4MZf/AIqj/Vmr/Og/1kpfyM+1aK+Kv+E18Zf9Dbr3"
    "/gxl/wDiq734VaT8R/GeoxT3HijxNY6Gvzy3hvph5oBI2REnDNkEE8hcHPOFONfIHQg6lSqkka0c9VeahTpttn0x"
    "RVTRrBNL0u3sEubu6EKbfOu52llkPUszNyST+A6AAACrdfPuyeh7yu1qFFFFIYUUUUAFFFFABRRRQAUUUUAFFFFA"
    "BRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRUdzClxbyQSGQJIhRjHIyMARjhlIKn3BBHagCS"
    "ivnr4teGfiD4VcajoXirxVqejFCZGN/K8tsVXLGTaQNmATvwAOhxwW8v/wCE18Zf9Dbr3/gxl/8Aiq9/DZE8TBVK"
    "dVNHhYjO1h5uFSm0z7Vor4q/4TXxl/0Nuvf+DGX/AOKo/wCE18Zf9Dbr3/gxl/8Aiq6P9Wav86MP9ZKX8jPtWivi"
    "r/hNfGX/AENuvf8Agxl/+Ko/4TXxl/0Nuvf+DGX/AOKo/wBWav8AOg/1kpfyM+1aK+Kv+E18Zf8AQ269/wCDGX/4"
    "qj/hNfGX/Q269/4MZf8A4qj/AFZq/wA6D/WSl/Iz7Vor4q/4TXxl/wBDbr3/AIMZf/iqP+E18Zf9Dbr3/gxl/wDi"
    "qP8AVmr/ADoP9ZKX8jPtWivir/hNfGX/AENuvf8Agxl/+Ko/4TXxl/0Nuvf+DGX/AOKo/wBWav8AOg/1kpfyM+1a"
    "K+Kv+E18Zf8AQ269/wCDGX/4qj/hNfGX/Q269/4MZf8A4qj/AFZq/wA6D/WSl/Iz7Vor4q/4TXxl/wBDbr3/AIMZ"
    "f/iqP+E18Zf9Dbr3/gxl/wDiqP8AVmr/ADoP9ZKX8jPtWivir/hNfGX/AENuvf8Agxl/+Ko/4TXxl/0Nuvf+DGX/"
    "AOKo/wBWav8AOg/1kpfyM+1aK+Kv+E18Zf8AQ269/wCDGX/4qj/hNfGX/Q269/4MZf8A4qj/AFZq/wA6D/WSl/Iz"
    "7Vor4q/4TXxl/wBDbr3/AIMZf/iqP+E18Zf9Dbr3/gxl/wDiqP8AVmr/ADoP9ZKX8jPtWivir/hNfGX/AENuvf8A"
    "gxl/+Ko/4TXxl/0Nuvf+DGX/AOKo/wBWav8AOg/1kpfyM+1aK+Kv+E18Zf8AQ269/wCDGX/4qj/hNfGX/Q269/4M"
    "Zf8A4qj/AFZq/wA6D/WSl/Iz7Vor4q/4TXxl/wBDbr3/AIMZf/iqP+E18Zf9Dbr3/gxl/wDiqP8AVmr/ADoP9ZKX"
    "8jMGiiivsT5EKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAoor2r4GfCj+0/I8Ue"
    "KLb/AEDiSyspF/4+PSRx/wA8/Rf4up+X7/Li8XTwlN1Kj/4J04XC1MVUVOmv+AVPhD8HpvEFvba/4jeS10xnDw2g"
    "UiS7jwTktkFEJxg9WGcbcqx+kLaCG2t47a2hjhhiQJHHGoVUUDAAA4AA4xUlFfn+OzCrjZ803p0Xb+u595gsDSwc"
    "OWC16vuFFFFcJ2hRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAV4N8XPgv/wAfniDwen/TSTSkj+u8wkH6ER49dp+6le80V14PG1cHU56b9V0Zy4vB0sXDkqL08j4M"
    "or6J+Ofwo/tPz/FHhe2/0/mS9so1/wCPj1kQf89PVf4uo+b7/wA7V+g4HHU8ZT54fNdj4PG4KphKnJP5PuFFFFdh"
    "xhRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAU"
    "UUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUV3Pwa8DTeNfEoEvljSrB45L8sxy6knESgEHLbWGRjaATnOAcq9aFCm6"
    "k3ZI1o0Z1qipwV2zqv2f/hrba/jxRr0XmadDKUtbR0O25dcZdsjDRg8YGdzAg8KQ30hUdtBDbW8dtbQxwwxIEjjj"
    "UKqKBgAAcAAcYqSvznH46eMquctui7I/QcDgoYSkoR36vuFFFFcR2BRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRR"
    "RQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABXhv7Qnw1tns7vxnocXlXEf7zUb"
    "aNCRKCeZlAHDDOW7EAtwQd3uVFdWDxlTCVVUh8/NdjlxeEhiqTpz+Xk+58GUV6p+0B8P/wDhGdXOv6XDbxaLfyhF"
    "hi+X7PMVJK7SfuttZhjgcrgALnyuv0bC4mGJpKrDZ/1Y/PsTh54eq6c90FFFFdBgFFFFABRRRQAUUUUAFFFFABRR"
    "RQAUUUUAFFFFABRRRQAUUUUAFFFFAG3RRRX8vn9nhRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFA"
    "BRRRQBe0HS7vWtZtNJsU3XF1KI0yCQuerHAJCgZJOOACa+s/B3h+y8MeH7bSLFEAiUGaRU2maTA3SHknJI9TgYA4"
    "Arz79nnwi+maU/ie9GLjUItlshVlaOHdkk54O8hSOOgBB+YivWK+uybBexp+1kvel+C/4J+X8V5v9ar/AFam/chv"
    "5v8A4G33hRRRXtHyQUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFF"
    "FFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFAFXVtOstW02fTtRtkubSddskb9CP5gg4II5BAI5r5M8b+HLvwr4kuN"
    "Hu283y8NFMEKrNGRkMAfxBxkAgjJxX17XBfGzwi/ijwuJ7MZ1DTd80KhWYypt+eMAfxHapHB5UDjJNeTm2C+sUue"
    "K96P4rt/X6n03DOb/UcT7Oo/cnv5Po/0f/APmSiiivjT9XCiiigAooooAKKKKACiiigAooooAKKKKACiiigAoooo"
    "AKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAK3/AAB4dm8U+K7PSEDiF233"
    "Mi5/dwryxzggHHAJGNxUd6wK+hP2cvDsNl4Yk8RSBHudRZkjYYJjhRiuOmQS4YkZIIVO4rty/DfWa6g9t36Hj55m"
    "H1DByqr4novV/wCW/wAj1G3hht4I7e3iSGGJQkcaKFVFAwAAOAAO1Poor7s/Gm76sKKKKACiiigAooooAKKKKACi"
    "iigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAoooo"
    "AKKKKAPl34z+F/8AhGvGU32eHZp99m4tdq4Vcn54xgADa3RRnClM9a4mvp/43eHYdd8C3VwAi3emK13DI2B8qjMi"
    "5wTgqDwMZZVycCvmCvic0wv1eu7bPVH69w5mP17BJy+KOj/R/NfiFFFFeae+FFFFABRRRQAUUUUAFFFFABRRRQAU"
    "UUUAFFFFABRRRQAUUUUAFFY/nTf89X/76NHnTf8APV/++jX6N/xDnE/8/o/cz8l/4i1g/wDoHl96Niisfzpv+er/"
    "APfRo86b/nq//fRo/wCIc4n/AJ/R+5h/xFrB/wDQPL70bFFY/nTf89X/AO+jR503/PV/++jR/wAQ5xP/AD+j9zD/"
    "AIi1g/8AoHl96Niisfzpv+er/wDfRo86b/nq/wD30aP+Ic4n/n9H7mH/ABFrB/8AQPL70bFFY/nTf89X/wC+jR50"
    "3/PV/wDvo0f8Q5xP/P6P3MP+ItYP/oHl96Niisfzpv8Anq//AH0aPOm/56v/AN9Gj/iHOJ/5/R+5h/xFrB/9A8vv"
    "RsUVj+dN/wA9X/76NHnTf89X/wC+jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/Om/56v/30aPOm/wCer/8AfRo/4hzi"
    "f+f0fuYf8Rawf/QPL70bFFY/nTf89X/76NHnTf8APV/++jR/xDnE/wDP6P3MP+ItYP8A6B5fejYorH86b/nq/wD3"
    "0aPOm/56v/30aP8AiHOJ/wCf0fuYf8Rawf8A0Dy+9HRaRYzapq1nptuyLNdzpBGzkhQzsFBOATjJ9K+x9PtLewsL"
    "extI/Lt7eJYokyTtRQABk8ngDrXzT+zJpsmofENtQl+1GLTbR5Vdf9X5j4jCucd1aQgcHK56A19O1lDI3lFWVOc1"
    "KTtscWY8Txz+nCpTg4RjfRvd9/68wooorc8kKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACvkb4h6Mvh/xrqukxqiwwzl"
    "oVRiwWNwHRctySFZQfcHk9a+ua8A/au0x4tQ0TXIftWJYntJmH+qTYd6DIHDHfJ1PIXgcGsKuTvNpwoxkovo36bH"
    "qZbxEsi5684OUWldJ266P5a/eeTUVj+dN/z1f/vo0edN/wA9X/76Na/8Q5xP/P6P3M7/APiLWD/6B5fejYorH86b"
    "/nq//fRo86b/AJ6v/wB9Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+dN/z1f/vo0edN/wA9X/76NH/EOcT/AM/o/cw/"
    "4i1g/wDoHl96Niisfzpv+er/APfRo86b/nq//fRo/wCIc4n/AJ/R+5h/xFrB/wDQPL70bFFY/nTf89X/AO+jR503"
    "/PV/++jR/wAQ5xP/AD+j9zD/AIi1g/8AoHl96Niisfzpv+er/wDfRo86b/nq/wD30aP+Ic4n/n9H7mH/ABFrB/8A"
    "QPL70bFFY/nTf89X/wC+jR503/PV/wDvo0f8Q5xP/P6P3MP+ItYP/oHl96Niisfzpv8Anq//AH0aPOm/56v/AN9G"
    "j/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+dN/wA9X/76NHnTf89X/wC+jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/Om/56"
    "v/30aPOm/wCer/8AfRo/4hzif+f0fuYf8Rawf/QPL70Mooor9aPwoKKKKACiiigAooooAKKKKACiiigAooooAKKK"
    "KACiiigAooooA+kP2VdI+y+EtT1h0uEkvrsRLvGEeOJeGXjn5nkBOSPlxwQa9jrjvgnp82mfCzQLado2d7c3AKEk"
    "bZXaVRyBztcA++evWuxr80zKr7XF1Jeb/DQ/RsupeywtOPl+eoUUUVxHYFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABX"
    "nf7ROkf2p8L72VUuJJdPlju41iGc4OxiwwflCO7HpjbnOAa9ErM8WafNq3hbVtKtmjSa8sZreNpCQoZ0KgnAJxk+"
    "hrowlX2NeFTs0YYql7WjOHdM+H6KKK/UD80CiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiig"
    "AooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigD7g8J6fNpPhbSdKuWjeazsYbeRoySpZECkjIBxke"
    "grToor8plJyk5PqfqEYqMVFdAoooqSgooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKK"
    "ACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKAPhfWtPm0nWb3Srlo3ms7iS3"
    "kaMkqWRipIyAcZHoKqVvfEb/AJKF4k/7C11/6NasGv1SlJypxk+qR+Y1YqM3FdGFFFFaGYUUUUAFFFFABRRRQAUU"
    "UUAFFFFABRRRQAUUUUAFFFFAH3nRRRX5OfqQUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABR"
    "RRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABR"
    "RRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRXxV/wmvjL/obde/8"
    "GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFV9P/qzV/nR83/rJS/kZ9q0V8Vf8Jr4y/wCht17/AMGMv/xVH/Ca+Mv+ht17"
    "/wAGMv8A8VR/qzV/nQf6yUv5GfatFfFX/Ca+Mv8Aobde/wDBjL/8VR/wmvjL/obde/8ABjL/APFUf6s1f50H+slL"
    "+Rn2rRXxV/wmvjL/AKG3Xv8AwYy//FUf8Jr4y/6G3Xv/AAYy/wDxVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/wCht17/"
    "AMGMv/xVH/Ca+Mv+ht17/wAGMv8A8VR/qzV/nQf6yUv5GfatFfFX/Ca+Mv8Aobde/wDBjL/8VR/wmvjL/obde/8A"
    "BjL/APFUf6s1f50H+slL+Rn2rRXxV/wmvjL/AKG3Xv8AwYy//FUf8Jr4y/6G3Xv/AAYy/wDxVH+rNX+dB/rJS/kZ"
    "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"
    "xkDhpAoJ56Zz19DW9pXiHQNWuGttK1zTL+ZULtHbXaSsFBAyQpJxkgZ9xXBPDVqfxwa9UzthiKVT4JJ+jRp0UUVi"
    "bBRRRQAUUUUAFFUNX1rRtH8r+19WsNP87PlfarlIt+MZxuIzjI6eorB1f4l+A9L8r7T4nsJPNzt+ysbnGMZz5Qbb"
    "174zzjoa2p4erU+CLfojKdelT+OSXqzraK8s1D48eCLW8eCCLV76NcYngtlCPkA8B3VuOnIHT05ridX/AGhdZl8r"
    "+yPD1haYz5v2qZ593TGNuzb365zkdMc91LJsbV2hb10OKrm+Dp7zv6an0TVDV9a0bR/K/tfVrDT/ADs+V9quUi34"
    "xnG4jOMjp6ivlDXvip481jesviC4tIjKZVjsgINnXChkw5UA9GY9ATkjNcdczzXNxJc3M0k00rl5JJGLM7E5JJPJ"
    "JPOa9ShwzN61Zpemv+R5lbiOC0pQv66H0x4l+O/hLT0ZdGhu9Zm2BlKoYIs7sFWZxuBA54QjkDPXHlfjD4zeMdeR"
    "7a0nj0W1LsQLIlZSu4FQ0pOcjGMpszk5GDgeb0V7eGybCYfVRu+71/4H4HjYjN8VX0crLstP+D+JJczzXNxJc3M0"
    "k00rl5JJGLM7E5JJPJJPOajoor1djzNwooooEFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFF"
    "FABRRRQAUUUUAFFFFABRRRQAUUUUAfedFFFfk5+pBRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFA"
    "BRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUU"
    "UUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFA"
    "BRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUU"
    "UUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFA"
    "BRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFfFX/Ca+Mv8A"
    "obde/wDBjL/8VR/wmvjL/obde/8ABjL/APFV9P8A6s1f50fN/wCslL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJ"
    "r4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f5"
    "0H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/ob"
    "de/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3X"
    "v/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+R"
    "n2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/"
    "AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8A"
    "FUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/"
    "wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJ"
    "r4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f5"
    "0H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/ob"
    "de/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3X"
    "v/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+R"
    "n2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/"
    "AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8A"
    "FUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/"
    "wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJ"
    "r4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f5"
    "0H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/ob"
    "de/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3X"
    "v/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+R"
    "n2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/"
    "AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8A"
    "FUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/"
    "wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJ"
    "r4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f5"
    "0H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/ob"
    "de/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3X"
    "v/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+R"
    "n2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/"
    "AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8A"
    "FUf6s1f50H+slL+Rn2rRXxV/wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+Rn2rRXxV/"
    "wmvjL/obde/8GMv/AMVR/wAJr4y/6G3Xv/BjL/8AFUf6s1f50H+slL+RmDRRRX2J8iFFFFABRRRQAUUUUAFFFFAB"
    "RRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUU"
    "UAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFAB"
    "RRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUU"
    "UAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFAB"
    "RRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUU"
    "UAFFFFABRRRQBt0UUV/L5/Z4UUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQA"
    "UUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFF"
    "FABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQA"
    "UUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFF"
    "FABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQA"
    "UUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRWP503/PV/wDvo0edN/z1f/vo1+jf"
    "8Q5xP/P6P3M/Jf8AiLWD/wCgeX3o2KKx/Om/56v/AN9Gjzpv+er/APfRo/4hzif+f0fuYf8AEWsH/wBA8vvRsUVj"
    "+dN/z1f/AL6NHnTf89X/AO+jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/Om/wCer/8AfRo86b/nq/8A30aP+Ic4n/n9"
    "H7mH/EWsH/0Dy+9GxRWP503/AD1f/vo0edN/z1f/AL6NH/EOcT/z+j9zD/iLWD/6B5fejYorH86b/nq//fRo86b/"
    "AJ6v/wB9Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+dN/z1f/vo0edN/wA9X/76NH/EOcT/AM/o/cw/4i1g/wDoHl96"
    "Niisfzpv+er/APfRo86b/nq//fRo/wCIc4n/AJ/R+5h/xFrB/wDQPL70bFFY/nTf89X/AO+jR503/PV/++jR/wAQ"
    "5xP/AD+j9zD/AIi1g/8AoHl96Niisfzpv+er/wDfRo86b/nq/wD30aP+Ic4n/n9H7mH/ABFrB/8AQPL70bFFY/nT"
    "f89X/wC+jR503/PV/wDvo0f8Q5xP/P6P3MP+ItYP/oHl96Niisfzpv8Anq//AH0aPOm/56v/AN9Gj/iHOJ/5/R+5"
    "h/xFrB/9A8vvRsUVj+dN/wA9X/76NHnTf89X/wC+jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/Om/56v/30aPOm/wCe"
    "r/8AfRo/4hzif+f0fuYf8Rawf/QPL70bFFY/nTf89X/76NHnTf8APV/++jR/xDnE/wDP6P3MP+ItYP8A6B5fejYo"
    "rH86b/nq/wD30aPOm/56v/30aP8AiHOJ/wCf0fuYf8Rawf8A0Dy+9GxRWP503/PV/wDvo0edN/z1f/vo0f8AEOcT"
    "/wA/o/cw/wCItYP/AKB5fejYorH86b/nq/8A30aPOm/56v8A99Gj/iHOJ/5/R+5h/wARawf/AEDy+9GxRWP503/P"
    "V/8Avo0edN/z1f8A76NH/EOcT/z+j9zD/iLWD/6B5fejYorH86b/AJ6v/wB9Gjzpv+er/wDfRo/4hzif+f0fuYf8"
    "Rawf/QPL70bFFY/nTf8APV/++jR503/PV/8Avo0f8Q5xP/P6P3MP+ItYP/oHl96Niisfzpv+er/99Gjzpv8Anq//"
    "AH0aP+Ic4n/n9H7mH/EWsH/0Dy+9GxRWP503/PV/++jR503/AD1f/vo0f8Q5xP8Az+j9zD/iLWD/AOgeX3o2KKx/"
    "Om/56v8A99Gjzpv+er/99Gj/AIhzif8An9H7mH/EWsH/ANA8vvRsUVj+dN/z1f8A76NHnTf89X/76NH/ABDnE/8A"
    "P6P3MP8AiLWD/wCgeX3o2KKx/Om/56v/AN9Gjzpv+er/APfRo/4hzif+f0fuYf8AEWsH/wBA8vvRsUVj+dN/z1f/"
    "AL6NHnTf89X/AO+jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/Om/wCer/8AfRo86b/nq/8A30aP+Ic4n/n9H7mH/EWs"
    "H/0Dy+9GxRWP503/AD1f/vo0edN/z1f/AL6NH/EOcT/z+j9zD/iLWD/6B5fejYorH86b/nq//fRo86b/AJ6v/wB9"
    "Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+dN/z1f/vo0edN/wA9X/76NH/EOcT/AM/o/cw/4i1g/wDoHl96Niisfzpv"
    "+er/APfRo86b/nq//fRo/wCIc4n/AJ/R+5h/xFrB/wDQPL70bFFY/nTf89X/AO+jR503/PV/++jR/wAQ5xP/AD+j"
    "9zD/AIi1g/8AoHl96Niisfzpv+er/wDfRo86b/nq/wD30aP+Ic4n/n9H7mH/ABFrB/8AQPL70bFFY/nTf89X/wC+"
    "jR503/PV/wDvo0f8Q5xP/P6P3MP+ItYP/oHl96Niisfzpv8Anq//AH0aPOm/56v/AN9Gj/iHOJ/5/R+5h/xFrB/9"
    "A8vvRsUVj+dN/wA9X/76NHnTf89X/wC+jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/Om/56v/30aPOm/wCer/8AfRo/"
    "4hzif+f0fuYf8Rawf/QPL70bFFY/nTf89X/76NHnTf8APV/++jR/xDnE/wDP6P3MP+ItYP8A6B5fejYorH86b/nq"
    "/wD30aPOm/56v/30aP8AiHOJ/wCf0fuYf8Rawf8A0Dy+9GxRWP503/PV/wDvo0edN/z1f/vo0f8AEOcT/wA/o/cw"
    "/wCItYP/AKB5fejYorH86b/nq/8A30aPOm/56v8A99Gj/iHOJ/5/R+5h/wARawf/AEDy+9GxRWP503/PV/8Avo0e"
    "dN/z1f8A76NH/EOcT/z+j9zD/iLWD/6B5fejYorH86b/AJ6v/wB9Gjzpv+er/wDfRo/4hzif+f0fuYf8Rawf/QPL"
    "70bFFY/nTf8APV/++jR503/PV/8Avo0f8Q5xP/P6P3MP+ItYP/oHl96GUUUV+tH4UFFFFABRRRQAUUUUAFFFFABR"
    "RRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABR"
    "RRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABR"
    "RRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQB950UUV+Tn6kFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAF"
    "FFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRR"
    "QAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAF"
    "FFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRR"
    "QAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAF"
    "FFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUV8Vf8Jr4y/wCht17/AMGMv/xVH/Ca"
    "+Mv+ht17/wAGMv8A8VX0/wDqzV/nR83/AKyUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAV"
    "R/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/C"
    "a+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmv"
    "jL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQ"
    "f6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht1"
    "7/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/"
    "8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5Gf"
    "atFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8A"
    "xVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAV"
    "R/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/C"
    "a+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmv"
    "jL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQ"
    "f6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht1"
    "7/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/"
    "8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5Gf"
    "atFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8A"
    "xVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAV"
    "R/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/C"
    "a+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmv"
    "jL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQ"
    "f6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht1"
    "7/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/"
    "8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5Gf"
    "atFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8A"
    "xVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAV"
    "R/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/C"
    "a+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmv"
    "jL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQ"
    "f6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht1"
    "7/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/"
    "8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5Gf"
    "atFfFX/Ca+Mv+ht17/wYy/8AxVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GfatFfFX/Ca+Mv+ht17/wYy/8A"
    "xVH/AAmvjL/obde/8GMv/wAVR/qzV/nQf6yUv5GYNFFFfYnyIUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFF"
    "FFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQ"
    "AUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFF"
    "FFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQ"
    "AUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFF"
    "FFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFAG3RRR"
    "X8vn9nhRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABR"
    "RRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABR"
    "RRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABR"
    "RRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFY/nTf89X/AO+jR503/PV/++jX6N/xDnE/8/o/cz8l/wCI"
    "tYP/AKB5fejYorH86b/nq/8A30aPOm/56v8A99Gj/iHOJ/5/R+5h/wARawf/AEDy+9GxRWP503/PV/8Avo0edN/z"
    "1f8A76NH/EOcT/z+j9zD/iLWD/6B5fejYorH86b/AJ6v/wB9Gjzpv+er/wDfRo/4hzif+f0fuYf8Rawf/QPL70bF"
    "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"
    "FABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQA"
    "UUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFF"
    "FABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQA"
    "UUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFF"
    "FABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFAH3nRRR"
    "X5OfqQUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUU"
    "UUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFA"
    "BRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUU"
    "UUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFA"
    "BRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUU"
    "UUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRXxV/wmvjL/AKG3Xv8AwYy//FUf8Jr4y/6G3Xv/AAYy/wDx"
    "VfT/AOrNX+dHzf8ArJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q"
    "0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDF"
    "Uf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH"
    "+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr"
    "4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+M"
    "v+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/"
    "rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv"
    "/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/w"
    "Yy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q"
    "0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDF"
    "Uf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH"
    "+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr"
    "4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+M"
    "v+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/"
    "rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv"
    "/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/w"
    "Yy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q"
    "0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDF"
    "Uf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH"
    "+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr"
    "4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+M"
    "v+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/"
    "rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv"
    "/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/w"
    "Yy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q"
    "0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDF"
    "Uf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH"
    "+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr"
    "4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+M"
    "v+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/"
    "rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv"
    "/BjL/wDFUf8ACa+Mv+ht17/wYy//ABVH+rNX+dB/rJS/kZ9q0V8Vf8Jr4y/6G3Xv/BjL/wDFUf8ACa+Mv+ht17/w"
    "Yy//ABVH+rNX+dB/rJS/kZg0UUV9ifIhRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUU"
    "UAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFAB"
    "RRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUU"
    "UAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFAB"
    "RRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUU"
    "UAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAbdFFFfy+f2eFFFFABRRRQA"
    "UUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFF"
    "FABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQA"
    "UUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFF"
    "FABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQA"
    "UUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFF"
    "FABRRRQAUUUUAFFFFABRRRQAUVj+dN/z1f8A76NHnTf89X/76Nfo3/EOcT/z+j9zPyX/AIi1g/8AoHl96Niisfzp"
    "v+er/wDfRo86b/nq/wD30aP+Ic4n/n9H7mH/ABFrB/8AQPL70bFFY/nTf89X/wC+jR503/PV/wDvo0f8Q5xP/P6P"
    "3MP+ItYP/oHl96Niisfzpv8Anq//AH0aPOm/56v/AN9Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+dN/wA9X/76NHnT"
    "f89X/wC+jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/Om/56v/30aPOm/wCer/8AfRo/4hzif+f0fuYf8Rawf/QPL70b"
    "FFY/nTf89X/76NHnTf8APV/++jR/xDnE/wDP6P3MP+ItYP8A6B5fejYorH86b/nq/wD30aPOm/56v/30aP8AiHOJ"
    "/wCf0fuYf8Rawf8A0Dy+9GxRWP503/PV/wDvo0edN/z1f/vo0f8AEOcT/wA/o/cw/wCItYP/AKB5fejYorH86b/n"
    "q/8A30aPOm/56v8A99Gj/iHOJ/5/R+5h/wARawf/AEDy+9GxRWP503/PV/8Avo0edN/z1f8A76NH/EOcT/z+j9zD"
    "/iLWD/6B5fejYorH86b/AJ6v/wB9Gjzpv+er/wDfRo/4hzif+f0fuYf8Rawf/QPL70bFFY/nTf8APV/++jR503/P"
    "V/8Avo0f8Q5xP/P6P3MP+ItYP/oHl96Niisfzpv+er/99Gjzpv8Anq//AH0aP+Ic4n/n9H7mH/EWsH/0Dy+9GxRW"
    "P503/PV/++jR503/AD1f/vo0f8Q5xP8Az+j9zD/iLWD/AOgeX3o2KKx/Om/56v8A99Gjzpv+er/99Gj/AIhzif8A"
    "n9H7mH/EWsH/ANA8vvRsUVj+dN/z1f8A76NHnTf89X/76NH/ABDnE/8AP6P3MP8AiLWD/wCgeX3o2KKx/Om/56v/"
    "AN9Gjzpv+er/APfRo/4hzif+f0fuYf8AEWsH/wBA8vvRsUVj+dN/z1f/AL6NHnTf89X/AO+jR/xDnE/8/o/cw/4i"
    "1g/+geX3o2KKx/Om/wCer/8AfRo86b/nq/8A30aP+Ic4n/n9H7mH/EWsH/0Dy+9GxRWP503/AD1f/vo0edN/z1f/"
    "AL6NH/EOcT/z+j9zD/iLWD/6B5fejYorH86b/nq//fRo86b/AJ6v/wB9Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+d"
    "N/z1f/vo0edN/wA9X/76NH/EOcT/AM/o/cw/4i1g/wDoHl96Niisfzpv+er/APfRo86b/nq//fRo/wCIc4n/AJ/R"
    "+5h/xFrB/wDQPL70bFFY/nTf89X/AO+jR503/PV/++jR/wAQ5xP/AD+j9zD/AIi1g/8AoHl96Niisfzpv+er/wDf"
    "Ro86b/nq/wD30aP+Ic4n/n9H7mH/ABFrB/8AQPL70bFFY/nTf89X/wC+jR503/PV/wDvo0f8Q5xP/P6P3MP+ItYP"
    "/oHl96Niisfzpv8Anq//AH0aPOm/56v/AN9Gj/iHOJ/5/R+5h/xFrB/9A8vvRsUVj+dN/wA9X/76NHnTf89X/wC+"
    "jR/xDnE/8/o/cw/4i1g/+geX3o2KKx/Om/56v/30aPOm/wCer/8AfRo/4hzif+f0fuYf8Rawf/QPL70bFFY/nTf8"
    "9X/76NHnTf8APV/++jR/xDnE/wDP6P3MP+ItYP8A6B5fejYorH86b/nq/wD30aPOm/56v/30aP8AiHOJ/wCf0fuY"
    "f8Rawf8A0Dy+9GxRWP503/PV/wDvo0edN/z1f/vo0f8AEOcT/wA/o/cw/wCItYP/AKB5fejYorH86b/nq/8A30aP"
    "Om/56v8A99Gj/iHOJ/5/R+5h/wARawf/AEDy+9GxRWP503/PV/8Avo0edN/z1f8A76NH/EOcT/z+j9zD/iLWD/6B"
    "5fejYorH86b/AJ6v/wB9Gjzpv+er/wDfRo/4hzif+f0fuYf8Rawf/QPL70bFFY/nTf8APV/++jR503/PV/8Avo0f"
    "8Q5xP/P6P3MP+ItYP/oHl96Niisfzpv+er/99Gjzpv8Anq//AH0aP+Ic4n/n9H7mH/EWsH/0Dy+9GxRWP503/PV/"
    "++jR503/AD1f/vo0f8Q5xP8Az+j9zD/iLWD/AOgeX3o2KKx/Om/56v8A99Gjzpv+er/99Gj/AIhzif8An9H7mH/E"
    "WsH/ANA8vvRsUVj+dN/z1f8A76NHnTf89X/76NH/ABDnE/8AP6P3MP8AiLWD/wCgeX3o2KKx/Om/56v/AN9Gjzpv"
    "+er/APfRo/4hzif+f0fuYf8AEWsH/wBA8vvRsUVj+dN/z1f/AL6NHnTf89X/AO+jR/xDnE/8/o/cw/4i1g/+geX3"
    "o2KKx/Om/wCer/8AfRo86b/nq/8A30aP+Ic4n/n9H7mH/EWsH/0Dy+9GxRWP503/AD1f/vo0edN/z1f/AL6NH/EO"
    "cT/z+j9zD/iLWD/6B5fehlFFFfrR+FBRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABR"
    "RRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABR"
    "RRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUU"
    "AFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAf/Z"
)


def make_media():
    tiny = os.path.join(OUT, "tiny.jpg")
    with open(tiny, "wb") as f:
        f.write(base64.b64decode(TINY_JPEG_B64 + "=" * (-len(TINY_JPEG_B64) % 4)))
    big = os.path.join(OUT, "big60.jpg")
    with open(big, "wb") as f:
        f.write(open(tiny, "rb").read())
        f.seek(60 * 1024 * 1024)
        f.write(b"\0")
    log("media bytes:", os.path.getsize(tiny), os.path.getsize(big))
    clip = os.path.join(OUT, "clip.mp4")
    try:
        r = subprocess.run(["ffmpeg", "-y", "-f", "lavfi", "-i", "testsrc=size=480x640:rate=15", "-t", "10", "-b:v", "5M", "-pix_fmt", "yuv420p", clip], capture_output=True, text=True)
        log("ffmpeg clip rc", r.returncode)
    except FileNotFoundError:
        log("ffmpeg missing - video clip not generated")
    shell("mkdir -p /sdcard/Pictures /sdcard/Download /sdcard/Movies")
    adb("push", tiny, "/sdcard/Pictures/e2e.jpg")
    adb("push", big, "/sdcard/Download/big60.jpg")
    if os.path.exists(clip):
        adb("push", clip, "/sdcard/Movies/e2e.mp4")
        shell("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Movies/e2e.mp4")
    shell("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Pictures/e2e.jpg")
    shell("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/big60.jpg")


def at_chat_list():
    """واقفين على قايمة المحادثات؟

    «دوّر على محادثة» كان نص حقل البحث. اتغيّر: الشريط بقى Button بـ
    content-desc «ابحث» (39-invite.xml في رن 52793375581). الدالة القديمة
    كانت بترجّع False والتطبيق واقف على القايمة فعلًا — فالسيناريو بيقول
    «التسجيل ماوصلش للقائمة» وهو وصل، والحساب اتعمل.

    بنعرفها من زرار «محادثة جديدة» (FAB القايمة) ومن تاب «الدردشات»،
    والاحتياط القديم سايبه.
    """
    ns = nodes(ui("cl"))
    return (
        find(ns, "محادثة جديدة") is not None
        or find(ns, "دوّر على محادثة") is not None
    )


def redeem_invite():
    ns = nodes(ui("invite"))
    if not find(ns, "كود دعوة"):
        return False
    screencap("invite-wall")
    if not INVITE:
        fail("invite", "سور الدعوة ظهر ومفيش كود")
        return False
    f = [n for n in ns if "EditText" in n["c"]]
    if f:
        tap_xy(f[0]["x"], f[0]["y"], "invite-field")
        type_text(INVITE)
    hide_kb()
    tap("تفعيل", timeout=10, label="redeem")
    time.sleep(6)
    screencap("after-invite")
    return at_chat_list()


def complete_profile_setup(username, invite, tag):
    """يخلّص شاشة «بروفايلك» اللي بتطلع بعد التسجيل قبل القائمة.

    التسجيل بيعمل صف بروفايل بـ`onboarded = false` (`tg_handle_new_user` في
    `supabase/000a_schema.sql`)، و`app.dart` بيفتح الشاشة دي لحد ما المستخدم
    يختار اسم مستخدم — من غير الخطوة دي السيناريو بيفضل واقف عليها ومش
    بيوصل للقائمة.

    بترجّع: `None` لو الشاشة مش موجودة (الحساب مش جديد)، `True` لو
    اتخلّصت، و`False` لو موجودة وفشلت.
    """
    if not wait_for("يلا نبدأ", timeout=8, tag=tag + "-profile"):
        return None
    screencap(tag + "-profile-setup")
    f = edit_fields(tag + "-profile")
    if len(f) < 2:
        fail(tag, "حقول شاشة البروفايل %d — المفروض ٣" % len(f))
        return False
    tap_xy(f[0]["x"], f[0]["y"], tag + "-profile-username")
    clear_field()
    type_text(username)
    if invite:
        hide_kb()
        time.sleep(0.6)
        f = edit_fields_wait(tag + "-profile", tries=3)
        if len(f) < 2:
            fail(tag, "حقل كود الدعوة مش موجود في شاشة البروفايل")
            return False
        tap_xy(f[1]["x"], f[1]["y"], tag + "-profile-invite")
        clear_field()
        type_text(invite)
    hide_kb()
    time.sleep(0.6)
    if not tap("يلا نبدأ", timeout=10, label=tag + "-profile-save"):
        return False
    time.sleep(8)
    screencap(tag + "-after-profile")
    dismiss_system_dialogs()
    return True


def login_or_signup(email, password, username, name, tag):
    # **الجلسة ممكن تكون محفوظة أصلًا.** على الصورة دي التطبيق طلع على الشات
    # ليست مش شاشة الدخول (الرن 53247453364: الجهاز A كان داخل خلاص وطالع
    # فيه «الرسائل المحفوظة» و«E2E Android»)، والسيناريو يقول «شاشة الدخول
    # مش ظاهرة» وهو مش عيب — هو داخل. الدخول مش هدف في نفسه.
    if at_chat_list():
        ok(tag + "-already")
        return True
    if not wait_for("الإيميل", timeout=25, tag=tag + "-signin"):
        fail(tag, "شاشة الدخول مش ظاهرة")
        return False
    screencap(tag + "-signin")
    f = edit_fields()
    if len(f) >= 2:
        if not fill_all([email, password], tag + "-signin"):
            fail(tag, "ملء حقول الدخول فشل")
            return False
        hide_kb()
        time.sleep(1)
        tap("دخول", timeout=10, label=tag + "-login")
        time.sleep(8)
        dismiss_system_dialogs()
        if redeem_invite():
            return True
        if at_chat_list():
            ok(tag + "-login")
            return True
        screencap(tag + "-login-failed")
    log("login failed -> signup")
    tap("معنديش حساب", timeout=10, label=tag + "-tosignup")
    time.sleep(2)
    f = edit_fields()
    log("signup fields:", len(f))
    # فورم التسجيل في التطبيق ٥ حقول: اسمك، اسم المستخدم، الإيميل، كلمة السر،
    # وتأكيدها (`sign_in_screen.dart` — حقل «أكد كلمة السر» بيتحقق منه الفورم،
    # وفاضي معناه «أكد كلمة السر» والزرار مش بيكمّل). السيناريو كان بيملّي ٤
    # بس، فالتسجيل كان بيقف على الفاليديشن من غير ما يبعت أي طلب.
    values = [name, username, email, password]
    if len(f) >= 5:
        values.append(password)
    elif len(f) < 4:
        fail(tag, f"حقول التسجيل {len(f)} — أقل من ٤")
        screencap(tag + "-signup-fields")
        return False
    if not fill_all(values, tag + "-signup"):
        fail(tag, "ملء حقول التسجيل فشل")
        return False
    screencap(tag + "-signup-filled")
    # الكيبورد لازم يقفل قبل الدوس: بعد ملء ٥ حقول الكيبورد مفتوح وبيغطي
    # زرار «إنشاء حساب»، والـtap بيروح على الكيبورد مش على الزرار —
    # فيبان إن الزرار ميّت والتسجيل بايظ، وهو مش بايظ.
    # (مسار الدخول فوق كان بيعمل hide_kb؛ مسار التسجيل كان ناسيه.)
    # `fill_all` قفلت الكيبورد في آخرها؛ أي hide_kb زيادة هنا بتبعت BACK
    # على تطبيق مش محتاجه وترجّعه للهوم. بنتحقق بس إن الفورم لسه متملّي.
    if not any(n["t"] == email for n in nodes(ui(tag + "-precreate"))):
        fail(tag, "الفورم فضي قبل الدوس على «إنشاء حساب»")
        screencap(tag + "-empty-form")
        return False
    tap("إنشاء حساب", timeout=10, label=tag + "-create")
    time.sleep(10)
    screencap(tag + "-after-signup")
    dismiss_system_dialogs()
    # الحساب الجديد بيوصل شاشة «بروفايلك» الأول (onboarded = false)، مش
    # القائمة. لازم تتخلّص قبل redeem_invite: الشاشة دي فيها حقل
    # «كود الدعوة» كمان، فـredeem_invite لو سبقها بيكتب الكود في حقل اسم
    # المستخدم.
    profile = complete_profile_setup(username, INVITE, tag)
    if profile is False:
        fail(tag, "شاشة البروفايل ما اتخلّصتش: "
             + summary(nodes(ui(tag + "-stuck"))))
        return False
    if redeem_invite():
        return True
    if at_chat_list():
        ok(tag + "-signup")
        return True
    fail(tag, "التسجيل ماوصلش للقائمة: " + summary(nodes(ui(tag + "-stuck"))))
    return False


def back_to_chat_list():
    for _ in range(4):
        if at_chat_list():
            return True
        back()
    return at_chat_list()


def open_settings():
    w, _ = screen_size()
    tap_xy(70, 100, "appbar-left")
    time.sleep(2)
    if tap("الإعدادات", timeout=8):
        return True
    screencap("settings-miss")
    return False


def logout():
    if not back_to_chat_list():
        return False
    if not open_settings():
        return False
    if not tap("تسجيل الخروج", timeout=10):
        return False
    time.sleep(1.5)
    tap("تسجيل الخروج", timeout=6)
    return wait_for("الإيميل", timeout=20, tag="after-logout")


def sc2_messages():
    where = "S2-text+composer"
    try:
        if not tap_fab():
            fail(where, "زر المحادثة الجديدة مش موجود")
            return
        # «محادثة جديدة» هو **عنوان** الشيت مش زرار (View مش clickable)،
        # فالخيار اللي بيفتح البحث هو «محادثة جديدة / باسم المستخدم».
        tap("باسم المستخدم", timeout=12, label="newchat")
        if not wait_for("اسم المستخدم", timeout=15):
            fail(where, "شيت المحادثة الجديدة مش فتح")
            return
        enter_new_chat_user(PEER_USER)
        # من غير hide_kb: الزر فوق الكيبورد، وBACK بيخلي نتيجة البحث تختفي.
        tap_start_chat(label="open")
        if not wait_chat_open(timeout=25):
            fail(where, "المحادثة مش فتحت")
            return
        screencap("chat-open")
        f = composer_field()
        if not f:
            fail(where, "الكومبوزر مش موجود")
            return
        tap_xy(f["x"], f["y"], "composer")
        type_text("e2e message one")
        screencap("typed-one")
        tap_send()
        if wait_for("e2e message one", timeout=20):
            ok(where + "/send")
        else:
            fail(where, "الرسالة مش ظاهرة بعد الإرسال")
        screencap("after-send")
        f = composer_field()
        if f:
            tap_xy(f["x"], f["y"], "composer")
            type_text("draftleftbehind")
            screencap("draft-typed")
        back()
        time.sleep(2)
        if not tap_fab():
            fail(where, "الفاب مش موجود بعد الرجوع")
            return
        tap("مجموعة جديدة", timeout=12, label="newgroup")
        if not wait_for("اسم المجموعة", timeout=15):
            fail(where, "دايلوج الجروب مش فتح")
            return
        fill(0, "E2E group")
        fill(1, PEER_USER)
        hide_kb()
        screencap("group-filled")
        tap("أنشئ", timeout=10, label="creategroup")
        if not wait_chat_open(timeout=25):
            fail(where, "الجروب مش فتح")
            return
        screencap("group-open")
        ns = nodes(ui("group-check"))
        if find(ns, "draftleftbehind"):
            fail(where, "تسريب المسودة: نص المحادثة التانية ظهر في الجروب")
            screencap("composer-leak")
        else:
            ok(where + "/no-leak")
    except Exception as e:  # noqa: BLE001
        fail(where, "استثناء: %s" % e)
        screencap("s2-exception")


def sc3_big_attachment():
    where = "S3-big-attachment"
    try:
        if not tap_attach():
            fail(where, "زر المرفقات مش موجود")
            return
        if not tap("ملف", timeout=12, label="attach-file"):
            fail(where, "خيار «ملف» مش ظاهر في الشيت")
            return
        time.sleep(4)
        screencap("picker-open")
        ns = nodes(ui("picker"))
        if find(ns, "big60.jpg"):
            tap("big60.jpg", timeout=8)
        elif find(ns, "Downloads") or find(ns, "التنزيلات"):
            tap("Downloads" if find(ns, "Downloads") else "التنزيلات", timeout=8)
            time.sleep(3)
            if not tap("big60.jpg", timeout=10):
                fail(where, "الملف الكبير مش موجود في المنتقي")
                screencap("picker-nofile")
                return
        else:
            fail(where, "منتقي الملفات مش معروف: " + summary(ns))
            screencap("picker-unknown")
            return
        screencap("picked-big")
        time.sleep(2)
        screencap("after-pick-2s")
        seen = wait_for("ميجا", timeout=25, tag="bigmsg")
        screencap("after-pick-final")
        if seen:
            ok(where)
        else:
            fail(where, "مفيش أي رسالة عربية عن الحجم: " + summary(nodes(ui("big-final"))))
    except Exception as e:  # noqa: BLE001
        fail(where, "استثناء: %s" % e)
        screencap("s3-exception")


def sc4_status():
    where = "S4-status-image"
    try:
        if not back_to_chat_list():
            fail(where, "مش راجع لقائمة المحادثات")
            return
        screencap("chatlist")
        if not (tap("إضافة حالة", timeout=8) or tap("حالتي", timeout=6)):
            fail(where, "زر الحالة مش موجود")
            screencap("status-miss")
            return
        if not wait_for("حالة جديدة", timeout=15):
            fail(where, "شاشة الحالة الجديدة مش فتحت")
            return
        screencap("status-composer")
        tap("إضافة صورة", timeout=10, label="status-image")
        time.sleep(4)
        screencap("status-picker")
        ns = nodes(ui("status-picker"))
        if not tap("e2e.jpg", timeout=8):
            w, h = screen_size()
            cands = [n for n in ns if n["y"] > h * 0.2]
            if cands:
                tap_xy(cands[0]["x"], cands[0]["y"], "first-thumb")
        time.sleep(3)
        screencap("status-preview")
        if tap("نشر", timeout=15, label="publish"):
            time.sleep(8)
            screencap("status-after-publish")
            if wait_for("حالتي", timeout=20, tag="status-back"):
                ok(where)
            else:
                fail(where, "بعد النشر مش رجع للقائمة: " + summary(nodes(ui("status-end"))))
        else:
            fail(where, "زر النشر مش موجود")
    except Exception as e:  # noqa: BLE001
        fail(where, "استثناء: %s" % e)
        screencap("s4-exception")


def sc5_settings():
    where = "S5-settings-name"
    try:
        if not back_to_chat_list():
            fail(where, "مش راجع لقائمة المحادثات")
            return
        if not open_settings():
            fail(where, "الإعدادات مش فتحت")
            return
        screencap("settings")
        if not tap("الاسم والنبذة", timeout=10, label="account-settings"):
            fail(where, "خيار الاسم والنبذة مش موجود")
            return
        if not wait_for("الاسم الظاهر", timeout=15):
            fail(where, "شاشة الاسم مش فتحت")
            return
        screencap("name-screen")
        f = edit_fields()
        log("name fields:", len(f))
        if len(f) >= 1:
            fill(0, "E2E Android 2", f)
        if len(f) >= 2:
            fill(1, "e2e bio", f)
        hide_kb()
        screencap("name-filled")
        tap("حفظ", timeout=10, label="save")
        time.sleep(6)
        screencap("name-after-save")
        if wait_for("اتغير", timeout=15, tag="saved"):
            ok(where)
        else:
            fail(where, "مفيش تأكيد حفظ: " + summary(nodes(ui("name-end"))))
    except Exception as e:  # noqa: BLE001
        fail(where, "استثناء: %s" % e)
        screencap("s5-exception")



def tap_bottom_right_icon():
    ns = nodes(ui("bottom"))
    w, h = screen_size()
    cands = [n for n in ns if n["y"] > h * 0.80 and n["x"] > w * 0.60]
    if not cands:
        return False
    n = sorted(cands, key=lambda c: -c["x"])[0]
    tap_xy(n["x"], n["y"], "bottom-right-icon")
    return True


def long_press(needle, ms=900):
    ns = nodes(ui("lp"))
    n = find(ns, needle)
    if not n:
        return False
    shell("input swipe %d %d %d %d %d" % (n["x"], n["y"], n["x"], n["y"], ms))
    log('LONGPRESS "%s"' % needle)
    time.sleep(1.5)
    return True


def sc_video_status():
    where = "S6-video-status"
    try:
        if not back_to_chat_list():
            fail(where, "not on chat list")
            return
        screencap("chatlist-video")
        if not (tap("إضافة حالة", timeout=8) or tap("حالتي", timeout=6)):
            fail(where, "add-status button missing")
            return
        if not wait_for("حالة جديدة", timeout=15):
            fail(where, "new status screen did not open")
            return
        screencap("composer-new-status")
        if not tap_bottom_right_icon():
            fail(where, "video icon not found")
            return
        time.sleep(5)
        screencap("video-picker")
        ns = nodes(ui("vpicker"))
        if not (tap("e2e.mp4", timeout=6) or tap("e2e", timeout=4)):
            w, h = screen_size()
            cands = [n for n in ns if n["y"] > h * 0.2]
            if cands:
                tap_xy(cands[0]["x"], cands[0]["y"], "first-video")
        if not wait_for("فيديو جاهز للنشر", timeout=45):
            fail(where, "no video-ready text")
            screencap("video-not-ready")
            return
        screencap("video-ready")
        ns = nodes(ui("comment"))
        f = [n for n in ns if "EditText" in n["c"]]
        if f:
            tap_xy(f[-1]["x"], f[-1]["y"], "comment")
            type_text("e2e video status")
            hide_kb()
        screencap("comment-typed")
        tap("نشر", timeout=12, label="publish-video")
        time.sleep(10)
        screencap("after-publish")
        if not wait_for("حالتي", timeout=25):
            fail(where, "publish did not return to list")
            return
        screencap("list-with-my-status")
        ok(where + "/publish")
        if tap("حالتي", timeout=10, label="open-my-status"):
            time.sleep(6)
            screencap("viewer")
            time.sleep(4)
            screencap("viewer-playing")
            if find(nodes(ui("viewer2")), "لا مشاهدات"):
                ok(where + "/viewer-capsule")
            else:
                fail(where, "no views capsule")
            back()
            time.sleep(2)
        if long_press("حالتي"):
            screencap("longpress")
            if tap("حذف", timeout=8, label="delete"):
                time.sleep(1)
                tap("حذف", timeout=5)
                time.sleep(4)
                screencap("after-delete")
                if wait_for("تم حذف", timeout=12, tag="deleted"):
                    ok(where + "/delete")
                else:
                    fail(where, "no delete confirmation")
    except Exception as e:  # noqa: BLE001
        fail(where, "exception: %s" % e)
        screencap("s6-exception")


def start_record():
    try:
        os.remove("/tmp/stoprec")
    except FileNotFoundError:
        pass
    script = (
        "i=0; while [ ! -f /tmp/stoprec ]; do i=$((i+1)); "
        "adb shell screenrecord --size 720x1280 --bit-rate 4000000 --time-limit 170 "
        "/sdcard/seg_$i.mp4; done"
    )
    return subprocess.Popen(
        ["bash", "-c", script], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
    )


def stop_record(p):
    open("/tmp/stoprec", "w").close()
    time.sleep(1)
    subprocess.run(["adb", "shell", "pkill", "-INT", "screenrecord"], capture_output=True)
    time.sleep(3)
    p.terminate()
    segs = (shell("ls /sdcard/seg_*.mp4 2>/dev/null").stdout or "").split()
    names = []
    for s in segs:
        name = os.path.basename(s)
        adb("pull", s, os.path.join(OUT, name))
        names.append(name)
    log("video segments:", names)
    if names:
        with open(os.path.join(OUT, "concat.txt"), "w") as f:
            for s in names:
                f.write("file '%s'\n" % s)
        r = subprocess.run(
            ["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", "concat.txt",
             "-c", "copy", "e2e-full.mp4"],
            capture_output=True, text=True, cwd=OUT,
        )
        log("ffmpeg rc", r.returncode, (r.stderr or "")[-300:])


def voice_times(tag):
    """أوقات فقاعات الصوت الظاهرة على الشاشة (0:05 مثلاً).

    مش بناخد أي `HH:MM` عشان توقيت الرسالة نفسه بيطابق النمط ده كمان —
    بناخد الشكل اللي بيخص مدة صوتية تحت الدقيقة، وده اللي بيظهر على
    فقاعة الرسالة الصوتية.
    """
    out = []
    for n in nodes(ui(tag)):
        blob = (n.get("t") or "") + " " + (n.get("d") or "")
        out.extend(re.findall(r"\b0:0\d\b", blob))
    return out


def long_press_xy(x, y, ms=900, label=""):
    """ضغط مطوّل على نقطة. لازم للمايك: مالوش نص ولا content-desc."""
    shell("input swipe %d %d %d %d %d" % (x, y, x, y, ms))
    log('LONGPRESS_XY (%d,%d) %dms %s' % (x, y, ms, label))
    time.sleep(1.2)
    return True


def sc_voice():
    """S7: إرسال رسالة صوتية، تشغيلها، والتأكد إن المؤشر بيتحرك.

    عبدالله شكا إن مؤشر الصوت بيقف. التست مش بيبص على لقطة — بيقرا الوقت
    الظاهر على الفقاعة مرتين بفارق ثانيتين وبيتأكد إنه اتغيّر. **الوقت هو
    الدليل الوحيد إن التشغيل ماشي فعلًا**؛ لقطة الشاشة بتوريك فقاعة ساكنة
    في الحالتين.
    """
    where = "S7-voice"
    try:
        if not back_to_chat_list():
            fail(where, "مش راجع لقائمة المحادثات")
            return
        if not tap_fab():
            fail(where, "زر المحادثة الجديدة مش موجود")
            return
        # «محادثة جديدة» هو **عنوان** الشيت مش زرار (View مش clickable)،
        # فالخيار اللي بيفتح البحث هو «محادثة جديدة / باسم المستخدم».
        tap("باسم المستخدم", timeout=12, label="newchat")
        if not wait_for("اسم المستخدم", timeout=15):
            fail(where, "شيت المحادثة الجديدة مش فتح")
            return
        enter_new_chat_user(PEER_USER)
        # من غير hide_kb: الزر فوق الكيبورد، وBACK بيخلي نتيجة البحث تختفي.
        tap_start_chat(label="open")
        if not wait_chat_open(timeout=25):
            fail(where, "المحادثة مش فتحت")
            return
        screencap("voice-chat-open")

        # ١) تسجيل: المايك مالوش نص ولا content-desc، فبنحدده بالإحداثيات —
        # أقصى أيقونة في يمين شريط الكتابة (نفس منطق tap_bottom_right_icon).
        recorded = False
        w, h = screen_size()
        cands = [n for n in nodes(ui("voice-mic")) if n["y"] > h * 0.80 and n["x"] > w * 0.60]
        if cands:
            mic = sorted(cands, key=lambda c: -c["x"])[0]
            recorded = long_press_xy(mic["x"], mic["y"], ms=5000, label="mic")
        if not recorded:
            # مسار بديل: شيت المرفقات.
            if tap_attach():
                recorded = bool(tap_any(
                    ["تسجيل صوتي", "مقطع صوتي", "صوت"], timeout=6, label="voice-option"))
                if recorded:
                    time.sleep(4)
                    if not tap_any(["إرسال", "وقف", "إنهاء"], timeout=6, label="voice-stop"):
                        recorded = False
        screencap("voice-after-record")
        if not recorded:
            fail(where, "مش عارف أبدأ التسجيل — شوف XML في e2e-artifacts")
            return
        time.sleep(4)
        screencap("voice-sent")

        # ٢) الفقاعة ظهرت؟
        before = voice_times("voice-bubble")
        if not before:
            fail(where, "مفيش فقاعة صوتية بأي مدة ظاهرة بعد التسجيل")
            return
        ok(where + "/bubble")

        # ٣) التشغيل: دوس على الفقاعة واقرا الوقت مرتين.
        ns = nodes(ui("voice-tap"))
        bubble = None
        for n in ns:
            blob = (n.get("t") or "") + " " + (n.get("d") or "")
            if re.search(r"\b0:0\d\b", blob):
                bubble = n
                break
        if not bubble:
            fail(where, "مش لاقي الفقاعة أدوس عليها")
            return
        tap_xy(bubble["x"], bubble["y"], "voice-play")
        time.sleep(1.2)
        first = voice_times("voice-playing-1")
        screencap("voice-playing-1")
        time.sleep(2.5)
        second = voice_times("voice-playing-2")
        screencap("voice-playing-2")
        log("voice times: first=%s second=%s" % (first, second))
        if first == second:
            fail(where, "المؤشر واقف: الوقت مااتغيّرش بين قراءتين بفارق ٢.٥ ثانية (%s)" % first)
        else:
            ok(where + "/playing")
    except Exception as e:  # noqa: BLE001
        fail(where, "استثناء: %s" % e)
        screencap("s7-exception")


def main():
    log("=== start", time.strftime("%F %T"), "mode", MODE, "invite", bool(INVITE))
    adb("wait-for-device", timeout=300)
    for _ in range(90):
        if "1" in (shell("getprop sys.boot_completed").stdout or ""):
            break
        time.sleep(4)
    shell("wm dismiss-keyguard")
    shell("input keyevent 82")
    for k in ("window_animation_scale", "transition_animation_scale", "animator_duration_scale"):
        shell(f"settings put global {k} 0")
    log("screen size", screen_size())
    make_media()
    launch()
    screencap("launch")
    rec = start_record()
    try:
        if MODE == "voice":
            # سيناريو الصوت لوحده: أسرع من الـdemo، فالتشغيل في الـCI يبقى
            # دقايق مش ساعة، والبند اللي عبدالله شكا منه يبقى متحقق كل مرة.
            if login_or_signup(EMAIL, PASSWORD, ME_USER, ME_NAME, "voiceA"):
                sc_voice()
            else:
                fail("VOICE", "login failed")
            return
        if MODE == "demo":
            if login_or_signup(EMAIL, PASSWORD, ME_USER, ME_NAME, "demoA"):
                sc_demo()
                sc_demo_video()
                sc_demo2()
                sc_demo_textsize()
            else:
                fail("DEMO", "login failed")
            return
        if MODE == "video":
            if login_or_signup(VIDEO_EMAIL, VIDEO_PASSWORD, VIDEO_USER, "Status Test", "video"):
                sc_video_status()
            else:
                fail("S6-video-status", "video account login failed")
            return
        peer_ok = login_or_signup(PEER_EMAIL, PEER_PASSWORD, PEER_USER, PEER_NAME, "peer")
        logged_out = logout() if peer_ok else False
        main_ok = login_or_signup(EMAIL, PASSWORD, ME_USER, ME_NAME, "me") if logged_out else False
        if not main_ok:
            log("WARN main account not confirmed; continuing with whatever is on screen")
        if MODE == "recon":
            screencap("recon-final")
            ui("recon")
        else:
            sc2_messages()
            sc3_big_attachment()
            sc4_status()
            sc5_settings()
    except Exception as e:  # noqa: BLE001
        fail("main", "استثناء عام: %s" % e)
        screencap("main-exception")
    finally:
        try:
            stop_record(rec)
        except Exception:  # noqa: BLE001
            pass
        try:
            with open(os.path.join(OUT, "logcat.txt"), "w") as f:
                subprocess.run(["adb", "logcat", "-d", "-t", "3000"], stdout=f,
                               stderr=subprocess.DEVNULL, timeout=120)
        except Exception:  # noqa: BLE001
            pass
        log("=== RESULT", "FAIL" if FAILS else "PASS", len(FAILS), "fails")
        for w, why in FAILS:
            log("  -", w, ":", why)
        log("=== end", time.strftime("%F %T"))



# secrets from file (never env: CI prints env of action steps)
_SECRETS = {}
_sf = os.environ.get("E2E_SECRETS_FILE")
if _sf and os.path.exists(_sf):
    try:
        _SECRETS = json.load(open(_sf))
    except Exception:
        _SECRETS = {}
if _SECRETS.get("E2E_PASSWORD"):
    PASSWORD = _SECRETS["E2E_PASSWORD"]
if _SECRETS.get("E2E_VIDEO_PASSWORD"):
    VIDEO_PASSWORD = _SECRETS["E2E_VIDEO_PASSWORD"]


def demo_record_start():
    shell("rm -f /sdcard/demo.mp4")
    p = subprocess.Popen(["bash", "-c", "adb shell screenrecord --size 720x1280 --bit-rate 6000000 --time-limit 120 /sdcard/demo.mp4"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(2)
    log("RECORD start")
    return p


def demo_record_stop(p):
    subprocess.run(["adb", "shell", "pkill", "-INT", "screenrecord"], capture_output=True)
    time.sleep(3)
    try:
        p.terminate()
    except Exception:
        pass
    src = os.path.join(OUT, "demo.mp4")
    adb("pull", "/sdcard/demo.mp4", src)
    out = os.path.join(OUT, "demo-60s.mp4")
    r = subprocess.run(["ffmpeg", "-y", "-i", src, "-t", "60", "-c", "copy", out], capture_output=True, text=True)
    log("RECORD stop; ffmpeg rc", r.returncode, os.path.exists(out))

def tap_any(labels, timeout=6, label=""):
    """Tap the first label that exists on screen."""
    t0 = time.time()
    while time.time() - t0 < timeout:
        ns = nodes(ui("any"))
        for want in labels:
            n = find(ns, want)
            if n:
                shell(f"input tap {n['x']} {n['y']}")
                log('TAP_ANY "%s" @ %d,%d' % (want, n["x"], n["y"]))
                time.sleep(1.2)
                return want
        time.sleep(1.0)
    log("TAP_ANY none of %s (%s)" % (labels, label))
    return None


def open_chat(hint=None):
    ns = nodes(ui("chatlist"))
    rows = [n for n in ns if (n["t"] or n["d"]) and 300 < n["y"] < 2150]
    if hint:
        rows = [n for n in rows if hint in (n["t"] or n["d"])] or rows
    if not rows:
        log("open_chat: no rows on the chat list")
        return False
    tap_xy(rows[0]["x"], rows[0]["y"], "open-chat")
    time.sleep(2.0)
    return True


def pick_first_thumb(tag="picker"):
    w, h = screen_size()
    ns = nodes(ui(tag))
    cands = [n for n in ns if n["y"] > h * 0.2]
    if cands:
        tap_xy(cands[0]["x"], cands[0]["y"], "first-thumb")
        return True
    return False


def sc_demo():
    """One continuous take: list, chat, text, image, video+play, voice, reply, react, status, call."""
    where = "DEMO"
    try:
        if not back_to_chat_list():
            fail(where, "not on the chat list")
            return
        time.sleep(1)
        rec = demo_record_start()
        try:
            screencap("demo-1-list")
            if not open_chat():
                fail(where, "no conversation row on the list")
            screencap("demo-2-chat")
            f = composer_field()
            if f:
                tap_xy(f["x"], f["y"], "composer")
                type_text("hello from the emulator")
                tap_send()
                time.sleep(2.5)
                screencap("demo-3-sent")
            else:
                fail(where, "composer missing")
            if tap_attach():
                if tap("صورة من المعرض", timeout=6, label="image-pick"):
                    time.sleep(2.5)
                    if not tap("e2e.jpg", timeout=5):
                        pick_first_thumb("ipick")
                    time.sleep(4)
                    screencap("demo-4-image")
                else:
                    fail(where, "image option missing")
            if tap_attach():
                if tap("فيديو من المعرض", timeout=6, label="video-pick"):
                    time.sleep(2.5)
                    if not tap("e2e.mp4", timeout=5):
                        pick_first_thumb("vpick")
                    time.sleep(6)
                    screencap("demo-5-video")
                    ns = nodes(ui("bubbles"))
                    vids = [n for n in ns if n["y"] > 500 and ("فيديو" in (n["t"] + n["d"]) or "0:0" in (n["t"] + n["d"]))]
                    if vids:
                        tap_xy(vids[-1]["x"], vids[-1]["y"], "play-video")
                        time.sleep(3)
                        screencap("demo-6-video-playing")
                        back()
                        time.sleep(1)
                    else:
                        fail(where, "video bubble not found to play")
                else:
                    fail(where, "video option missing")
            if tap_attach():
                got = tap_any(["تسجيل صوتي", "مقطع صوتي", "صوت"], timeout=5, label="voice")
                if got:
                    time.sleep(4)
                    screencap("demo-7-voice")
                else:
                    fail(where, "voice option missing in the attachment sheet")
            if long_press("hello from the emulator"):
                if tap_any(["رد", "رد على"], timeout=5, label="reply"):
                    type_text("reply from the emulator")
                    tap_send()
                    time.sleep(2.5)
                    screencap("demo-8-reply")
                else:
                    fail(where, "reply action missing")
            if long_press("hello from the emulator"):
                ns = nodes(ui("react"))
                emojis = [n for n in ns if (n["t"] or n["d"]) and any(ch in (n["t"] + n["d"]) for ch in "❤👍😂😮😢🙏")]
                if emojis:
                    tap_xy(emojis[0]["x"], emojis[0]["y"], "react")
                    time.sleep(2)
                    screencap("demo-9-react")
                else:
                    fail(where, "reaction emoji missing")
            back()
            time.sleep(1.5)
            if tap("إضافة حالة", timeout=8, label="status-open"):
                time.sleep(2.5)
                screencap("demo-10-status")
                back()
                time.sleep(1)
            else:
                fail(where, "status button missing")
            if open_chat():
                if tap("مكالمة صوتية", timeout=8, label="call"):
                    time.sleep(4)
                    screencap("demo-11-call")
                    back()
                else:
                    fail(where, "call button missing")
        finally:
            demo_record_stop(rec)
        ok(where)
    except Exception as e:  # noqa: BLE001
        fail(where, "exception: %s" % e)
        screencap("demo-exception")


def sc_demo2():
    where = "DEMO2"
    try:
        if not composer_field():
            if not back_to_chat_list() or not open_chat():
                fail(where, "مش قادر أفتح شات")
                return
            time.sleep(2)
        tap("مكالمة صوتية", timeout=10, label="demo-call")
        time.sleep(6)
        screencap("demo-6-call")
        ui("call-screen")
        back()
        time.sleep(2)
        back_to_chat_list()
        time.sleep(1)
        if not tap("إضافة حالة", timeout=8):
            fail(where, "no add-status button")
            return
        if not wait_for("حالة جديدة", timeout=12, tag="demo-status"):
            fail(where, "status composer did not open")
            return
        tap("إضافة صورة", timeout=10, label="demo-status-image")
        time.sleep(4)
        if not tap("e2e.jpg", timeout=8):
            w, h = screen_size()
            ns = nodes(ui("spick"))
            cands = [n for n in ns if n["y"] > h * 0.2]
            if cands:
                tap_xy(cands[0]["x"], cands[0]["y"], "first-thumb")
        time.sleep(3)
        tap("نشر", timeout=15, label="demo-publish")
        time.sleep(6)
        screencap("demo-7-status-posted")
        tap("حالتي", timeout=10, label="demo-open-status")
        time.sleep(5)
        screencap("demo-8-status-view")
        back()
        ok(where)
    except Exception as e:  # noqa: BLE001
        fail(where, "exception: %s" % e)
        screencap("demo2-exception")


def sc_demo_video():
    where = "DEMO-VIDEO"
    try:
        if not composer_field():
            if not back_to_chat_list() or not open_chat():
                fail(where, "مش قادر أفتح شات")
                return
            time.sleep(2)
        if not tap_attach():
            fail(where, "attach button missing")
            return
        if not tap("فيديو من المعرض", timeout=10, label="video-pick"):
            fail(where, "video option missing")
            return
        time.sleep(5)
        screencap("demo-9-video-picker")
        if not tap("e2e.mp4", timeout=8):
            w, h = screen_size()
            ns = nodes(ui("vp"))
            cands = [n for n in ns if n["y"] > h * 0.2]
            if cands:
                tap_xy(cands[0]["x"], cands[0]["y"], "first-video")
        time.sleep(8)
        screencap("demo-10-video-bubble")
        back()
        time.sleep(3)
        screencap("demo-12-back-from-video")
        ok(where)
    except Exception as e:  # noqa: BLE001
        fail(where, "exception: %s" % e)
        screencap("demo-video-exception")


def sc_demo_textsize():
    where = "DEMO-TEXTSIZE"
    try:
        if not back_to_chat_list():
            fail(where, "not on chat list")
            return
        if not open_settings():
            fail(where, "settings did not open")
            return
        if not tap("الخلفية وحجم الخط", timeout=10, label="textsize"):
            fail(where, "text size option missing")
            return
        time.sleep(3)
        screencap("demo-13-textsize")
        ns = nodes(ui("ts"))
        opts = [n for n in ns if (n["t"] or n["d"]) and n["y"] > 300]
        if opts:
            tap_xy(opts[-1]["x"], opts[-1]["y"], "biggest-option")
        time.sleep(3)
        screencap("demo-14-textsize-changed")
        back()
        back()
        ok(where)
    except Exception as e:  # noqa: BLE001
        fail(where, "exception: %s" % e)
        screencap("demo-textsize-exception")

if __name__ == "__main__":
    main()
    sys.exit(1 if FAILS else 0)
