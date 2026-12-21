#!/usr/bin/env python3
"""الرد من الإشعار على محاكي أندرويد حقيقي.

السيناريو:
  A) التطبيق مفتوح → رسالة من حساب تاني → الإشعار بيطلع وفيه "رد" →
     التطبيق يتصغّر → الرد من الإشعار → الرسالة تتبعت مرة واحدة بس →
     فتح التطبيق وإظهار الرد في المحادثة.
  B) نفس الإشعار، بس بعد قتل عملية التطبيق (am kill) → الرد لسه شغال،
     ودا إثبات إن مسار الرد مش معتمد على الواجهة.
  C) الكتم من الإشعار: المحادثة تتكتم على السيرفر، والإشعار يتشال،
     ورسالة جديدة بعدها ما تعملش إشعار.

كل خطوة بتسجّل لقطة شاشة، وملف log.txt في e2e-artifacts.
الحسابات بتتعمل وقت التشغيل (مفيش أسرار متخزنة في الريبو).
"""
import json
import os
import re
import secrets
import shlex
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
import xml.etree.ElementTree as ET

BASE = "https://mgfjceiordojeptwtspy.supabase.co"
ANON = "sb_publishable_N0OiMXBGYePzn5Cnnzc_Rg_ZSLh6qGP"
def _invite_code():
    """كود الدعوة: من البيئة، وإلا من e2e/invite.txt جوه المستودع الخاص."""
    env = (os.environ.get("E2E_INVITE") or "").strip()
    if env:
        return env.upper()
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(os.path.dirname(here))
    for path in (
        os.path.join(root, "e2e", "invite.txt"),
        os.path.join(root, "invite.txt"),
        os.path.join(here, "invite.txt"),
    ):
        try:
            with open(path) as f:
                code = f.read().strip().upper()
                if code:
                    return code
        except OSError:
            continue
    return ""


INVITE = _invite_code()
OUT = os.environ.get("E2E_OUT", "e2e-artifacts")
PKG = "com.abdullah.messenger"
REPLY_TEXT = "reply-from-notification"
REPLY_TEXT_B = "reply-while-app-killed"
MSG_1 = "رسالة تجربة أولى"
MSG_2 = "رسالة تانية بعد الرد"
MSG_3 = "رسالة بعد الكتم"

os.makedirs(OUT, exist_ok=True)
LOG = open(os.path.join(OUT, "log.txt"), "a", buffering=1)
N = 0
FAILS = []


def log(*a):
    s = " ".join(str(x) for x in a)
    print(s, flush=True)
    LOG.write(s + "\n")


def fail(where, why):
    FAILS.append((where, why))
    log(f"RESULT FAIL [{where}] {why}")


def ok(where):
    log(f"RESULT PASS [{where}]")


# ---------------- REST ----------------
def api(path, method="GET", token=None, body=None, prefer=None):
    headers = {"apikey": ANON, "Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    if prefer:
        headers["Prefer"] = prefer
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=40) as resp:
            raw = resp.read().decode()
            return json.loads(raw) if raw.strip() else None
    except urllib.error.HTTPError as e:
        detail = e.read().decode()[:300]
        raise RuntimeError(f"{method} {path} -> {e.code}: {detail}") from None


def rest_login(email, password):
    out = api("/auth/v1/token?grant_type=password", "POST",
              body={"email": email, "password": password})
    return {"email": email, "password": password,
            "token": out["access_token"], "uid": out["user"]["id"]}


def accounts():
    """حسابين للاختبار.

    الأولوية لحساب الاختبار الموجود (E2E_EMAIL/E2E_PASSWORD من أسرار الريبو)
    ومعاه حساب النظير (E2E_PEER_EMAIL، وبنفس الباسورد افتراضيًا — نفس
    افتراض tools/e2e/android_e2e.py). لو مفيش أسرار، بنعمل حسابين جديدين
    بكود دعوة، وده بيحتاج الكود يكون لسه صالح.
    """
    email = (os.environ.get("E2E_EMAIL") or "").strip()
    password = os.environ.get("E2E_PASSWORD") or ""
    if email and password:
        try:
            me = rest_login(email, password)
            peer_email = (os.environ.get("E2E_PEER_EMAIL") or "e2e.peer@example.com").strip()
            peer_password = os.environ.get("E2E_PEER_PASSWORD") or password
            peer = rest_login(peer_email, peer_password)
            log("ACCOUNT me", me["email"], me["uid"][:8])
            log("ACCOUNT peer", peer["email"], peer["uid"][:8])
            return me, peer
        except Exception as e:  # noqa: BLE001
            log("E2E secrets did not log in:", e, "- falling back to fresh accounts")
    if not INVITE:
        raise RuntimeError("no invite code (e2e/invite.txt) and no usable E2E secrets")
    log("creating fresh accounts with invite", INVITE[:2] + "...")
    return new_account("a"), new_account("b")


def new_account(tag):
    stamp = int(time.time() * 1000)
    email = f"inline{tag}{stamp}@example.com"
    password = "Ir!" + secrets.token_urlsafe(12)
    out = api("/auth/v1/signup", "POST", body={
        "email": email,
        "password": password,
        "data": {"username": f"inline{tag}{stamp}", "display_name": f"Inline {tag}"},
    })
    token = out["access_token"]
    api("/rest/v1/rpc/redeem_invite", "POST", token=token, body={"p_code": INVITE})
    allowed = api("/rest/v1/rpc/is_allowed", "POST", token=token, body={})
    if allowed is not True:
        raise RuntimeError(f"account {email} not allowed")
    log("ACCOUNT", tag, email, out["user"]["id"][:8])
    return {"email": email, "password": password, "token": token, "uid": out["user"]["id"]}


def send_message(sender, chat_id, text):
    row = api("/rest/v1/messages", "POST", token=sender["token"], prefer="return=representation", body={
        "chat_id": chat_id,
        "sender_id": sender["uid"],
        "content": text,
        "type": "text",
        "client_msg_id": str(uuid.uuid4()),
    })
    log("SENT", text, "seq", row[0].get("seq") if row else "?")
    return row


def messages_with(reader, chat_id, text):
    rows = api(
        f"/rest/v1/messages?chat_id=eq.{chat_id}&content=eq.{urllib.parse.quote(text)}&select=id,content,client_msg_id,sender_id",
        "GET", token=reader["token"])
    return rows or []


# ---------------- adb ----------------
def adb(*args, timeout=180):
    try:
        return subprocess.run(["adb", *args], capture_output=True, text=True, timeout=timeout)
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
    global N
    for _ in range(5):
        r = shell("uiautomator dump /sdcard/ui.xml", timeout=90)
        if "dumped" in (r.stdout + r.stderr).lower():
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
        out.append({
            "t": n.get("text") or "",
            "d": n.get("content-desc") or "",
            "c": n.get("class") or "",
            "x": (x1 + x2) // 2,
            "y": (y1 + y2) // 2,
            "y1": y1,
            "x1": x1,
        })
    return out


def find(ns, needle):
    for n in ns:
        if n["t"] == needle or n["d"] == needle:
            return n
    for n in ns:
        if needle in n["t"] or needle in n["d"]:
            return n
    return None


def summary(ns):
    return " | ".join((n["t"] or n["d"])[:40] for n in ns if (n["t"] or n["d"]))[:1200]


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
            time.sleep(1.5)
            return True
        time.sleep(1.5)
    log(f'FAIL TAP "{needle}" not on screen: {summary(nodes(ui("tapfail")))}')
    screencap("tapfail-" + (label or re.sub(r"\W+", "_", needle)[:20]))
    return False


def tap_xy(x, y, why=""):
    shell(f"input tap {x} {y}")
    log(f"TAP_XY {x},{y} {why}")
    time.sleep(1.2)


def type_text(s):
    shell("input text " + shlex.quote(s))
    time.sleep(0.8)


def kb_shown():
    out = shell("dumpsys input_method").stdout or ""
    return ("mInputShown=true" in out) or ("mIsInputViewShown=true" in out)


def hide_kb():
    """يقفل الكيبورد بـ ESCAPE مش BACK.

    BACK بيقفل الشاشة نفسها لما الكيبورد مش مفتوح (أو لما الفوكس ضاع)،
    وده اللي كان بيرمي التطبيق على الهوم قبل الدوس على "دخول".
    """
    shell("input keyevent 111")
    time.sleep(0.8)


def foreground_package():
    out = shell("dumpsys activity activities").stdout or ""
    for line in out.splitlines():
        if "mResumedActivity" in line:
            m = re.search(r"([a-zA-Z0-9_.]+)/", line)
            if m:
                return m.group(1)
    return ""


def back():
    shell("input keyevent 4")
    time.sleep(1.2)


def launch():
    shell(f"monkey -p {PKG} -c android.intent.category.LAUNCHER 1")


def edit_fields():
    ns = nodes(ui("fields"))
    return sorted([n for n in ns if "EditText" in n["c"]], key=lambda n: (n["y1"], n["x1"]))


def edit_fields_wait(tries=8):
    for _ in range(tries):
        f = edit_fields()
        if f:
            return f
        time.sleep(1.0)
    return []


def clear_field():
    shell("input keyevent KEYCODE_MOVE_END")
    for _ in range(60):
        shell("input keyevent KEYCODE_DEL")
    time.sleep(0.4)


def fill_all(values):
    """يملأ الحقول بالترتيب، ويعيد قراءة الشجرة قبل كل دوسة.

    الكيبورد بيزحزح الشاشة، فإحداثيات اتقاست قبل الدوس بتبقى قديمة.
    """
    for i, value in enumerate(values):
        if i > 0:
            hide_kb()
            time.sleep(0.6)
        fields = edit_fields_wait()
        if i >= len(fields):
            log("WARN fields", len(fields), "wanted index", i)
            return False
        tap_xy(fields[i]["x"], fields[i]["y"], f"field{i}")
        clear_field()
        type_text(value)
    hide_kb()
    time.sleep(0.6)
    return True


def tap_lowest(needle, timeout=15):
    """يدوس على أعمق عنصر نصه/وصفه هو الـ needle بالظبط.

    زرار "دخول" و"الدخول بجوجل" الاتنين فيهم "دخول"، وزرار الإيميل هو اللي
    تحت الحقول — الدوس على أول تطابق بيودّي لصفحة جوجل.
    """
    t0 = time.time()
    while time.time() - t0 < timeout:
        ns = nodes(ui("taplow"))
        exact = [n for n in ns if n["t"] == needle or n["d"] == needle]
        if exact:
            n = max(exact, key=lambda x: x["y"])
            tap_xy(n["x"], n["y"], "lowest:" + needle)
            return True
        time.sleep(1.5)
    log(f'MISS lowest "{needle}": {summary(nodes(ui("taplow-miss")))}')
    return False


def at_chat_list():
    ns = nodes(ui("cl"))
    return find(ns, "محادثة جديدة") is not None or find(ns, "بروفايلك") is not None


def login(email, password):
    if not wait_for("الإيميل", timeout=30, tag="signin"):
        fail("login", "شاشة الدخول مش ظاهرة")
        return False
    if not fill_all([email, password]):
        fail("login", "ملء حقول الدخول فشل")
        return False
    hide_kb()
    if foreground_package() != PKG:
        log("WARN app left foreground after fill, relaunching")
        launch()
        time.sleep(8)
        if not fill_all([email, password]):
            fail("login", "إعادة الملء فشلت")
            return False
        hide_kb()
    if not tap_lowest("دخول", timeout=15):
        fail("login", "زرار الدخول مش موجود: " + summary(nodes(ui("login-miss"))))
        return False
    time.sleep(12)
    shell("wm dismiss-keyguard")
    screencap("after-login")
    for _ in range(20):
        if at_chat_list():
            ok("login")
            return True
        time.sleep(1.5)
    # ممكن يظهر حوار إذن الإشعارات أو البطارية
    for label in ("السماح", "مش دلوقتي", "موافق", "تمام"):
        tap(label, timeout=3, label="dialog-" + label)
    for _ in range(16):
        if at_chat_list():
            ok("login")
            return True
        time.sleep(1.5)
    fail("login", "ماوصلش لقايمة المحادثات: " + summary(nodes(ui("login-stuck"))))
    return False


# ---------------- الإشعار ----------------
def notifications_raw():
    return shell("dumpsys notification --noredact", timeout=120).stdout or ""


def our_notifications(raw):
    """عدد إشعاراتنا في اللوحة (بند pkg=...)."""
    return len(re.findall(r"pkg=com\.abdullah\.messenger", raw))


def has_reply_action(raw):
    return ("رد" in raw) and ("reply" in raw or "mute" in raw)


def wait_notification(before, timeout=120):
    t0 = time.time()
    while time.time() - t0 < timeout:
        raw = notifications_raw()
        count = our_notifications(raw)
        if count > before:
            log("NOTIF_ARRIVED count", before, "->", count)
            return raw
        time.sleep(3)
    log("NOTIF_MISS after", timeout, "s")
    return None


def open_shade():
    shell("cmd statusbar expand-notifications")
    time.sleep(3)
    screencap("shade")


def reply_from_notification(text, tag):
    """يفتح لوحة الإشعارات، يدوس "رد"، يكتب، يبعت."""
    open_shade()
    if not tap("رد", timeout=25, label=tag + "-reply-action"):
        fail(tag, "زرار الرد مش موجود على الإشعار")
        return False
    time.sleep(2)
    screencap(tag + "-reply-open")
    ns = nodes(ui(tag + "-reply-open"))
    fields = [n for n in ns if "EditText" in n["c"]]
    if not fields:
        fail(tag, "حقل الرد مش ظاهر: " + summary(ns))
        return False
    tap_xy(fields[0]["x"], fields[0]["y"], "reply-field")
    type_text(text)
    time.sleep(1.5)
    typed = [n for n in nodes(ui(tag + "-reply-typed")) if "EditText" in n["c"]]
    log("typed value:", (typed[0]["t"][:40] if typed else "<no field>"))
    screencap(tag + "-reply-typed")
    ns = nodes(ui(tag + "-reply-typed"))
    send = find(ns, "Send") or find(ns, "إرسال") or find(ns, "send")
    if send is None:
        # زرار الإرسال في الرد المضمّن أيقونة سهم من غير نص: بناخد أي
        # ImageButton/Button جوه نفس صف حقل الرد.
        field = [n for n in ns if "EditText" in n["c"]]
        fy = field[0]["y"] if field else None
        cands = [n for n in ns if ("ImageButton" in n["c"] or "Button" in n["c"])
                 and (fy is None or abs(n["y"] - fy) < 140)]
        if cands:
            send = max(cands, key=lambda n: n["x"])
    if send is not None:
        tap_xy(send["x"], send["y"], "reply-send")
    else:
        shell("input keyevent 66")
        log("ENTER for reply send")
    time.sleep(6)
    screencap(tag + "-after-send")
    return True


def collapse_shade():
    shell("cmd statusbar collapse")
    time.sleep(1.5)


def app_pid():
    out = shell(f"pidof {PKG}").stdout.strip()
    return out


# ---------------- main ----------------
def main():
    log("=== start", time.strftime("%F %T"))
    adb("wait-for-device", timeout=300)
    for _ in range(90):
        if "1" in (shell("getprop sys.boot_completed").stdout or ""):
            break
        time.sleep(4)
    shell("wm dismiss-keyguard")
    shell("input keyevent 82")
    for k in ("window_animation_scale", "transition_animation_scale", "animator_duration_scale"):
        shell(f"settings put global {k} 0")
    shell(f"pm grant {PKG} android.permission.POST_NOTIFICATIONS")
    shell(f"appops set {PKG} POST_NOTIFICATION allow")
    # المحاكي بينام بسرعة وده بيأخر FCM
    shell("dumpsys deviceidle disable")
    shell(f"cmd deviceidle whitelist +{PKG}")

    me, peer = accounts()
    chat = api("/rest/v1/rpc/create_direct_chat", "POST", token=peer["token"],
               body={"p_other": me["uid"]})
    log("CHAT", chat)

    launch()
    time.sleep(12)
    screencap("launch")
    if not login(me["email"], me["password"]):
        log("=== RESULT FAIL login")
        return
    time.sleep(3)
    screencap("chat-list")

    # ===== A) إشعار والتطبيق في المقدمة، بعدين الرد والتطبيق متصغّر =====
    before = our_notifications(notifications_raw())
    send_message(peer, chat, MSG_1)
    raw = wait_notification(before)
    if not raw:
        fail("A", "الإشعار مجاش والتطبيق في المقدمة")
    else:
        screencap("A-notification")
        log("A has reply action:", has_reply_action(raw))
    shell("input keyevent 3")  # home
    time.sleep(4)
    pid_before = app_pid()
    log("A app pid (background):", pid_before or "none")
    if not reply_from_notification(REPLY_TEXT, "A"):
        fail("A", "الرد من الإشعار فشل")
    else:
        time.sleep(4)
        rows = messages_with(peer, chat, REPLY_TEXT)
        log("A reply rows:", len(rows))
        if len(rows) == 1:
            ok("A-reply-sent-once")
        else:
            fail("A", f"عدد الردود {len(rows)} بدل 1")
    collapse_shade()
    launch()
    time.sleep(8)
    # لازم نفتح المحادثة نفسها: القايمة بتوري معاينة الرسالة، والرد لازم
    # يبان جوه الشات.
    if wait_for(MSG_1, timeout=25, tag="A-list"):
        tap(MSG_1, timeout=10, label="open-chat")
        time.sleep(5)
    screencap("A-chat-open")
    if wait_for(REPLY_TEXT, timeout=25, tag="A-chat-reply"):
        ok("A-visible-in-chat")
        screencap("A-chat-with-reply")
    else:
        fail("A", "الرد مش ظاهر في المحادثة: " + summary(nodes(ui("A-chat-miss"))))

    # ===== B) الرد والتطبيق مقفول =====
    # نرجع لقايمة المحادثات الأول: الشات المفتوح بيخفي إشعاراته.
    back()
    time.sleep(2)
    shell("input keyevent 3")
    time.sleep(6)
    before = our_notifications(notifications_raw())
    send_message(peer, chat, MSG_2)
    raw = wait_notification(before)
    if not raw:
        fail("B", "الإشعار التاني مجاش")
    else:
        screencap("B-notification")
    # am kill بيقتل عمليات الخلفية بس؛ التطبيق هنا لسه perceptible، فبنقتل
    # العملية نفسها من جوه حساب التطبيق (بناء debug بيسمح بـ run-as).
    pid = app_pid()
    if pid:
        shell(f"run-as {PKG} kill -9 {pid}")
    time.sleep(3)
    pid = app_pid()
    log("B app pid after kill:", pid or "none")
    if pid:
        fail("B", "التطبيق لسه شغال بعد القتل")
    if not reply_from_notification(REPLY_TEXT_B, "B"):
        fail("B", "الرد والتطبيق مقفول فشل")
    else:
        time.sleep(5)
        rows = messages_with(peer, chat, REPLY_TEXT_B)
        log("B reply rows:", len(rows))
        if len(rows) == 1:
            ok("B-reply-killed-once")
        else:
            fail("B", f"عدد الردود {len(rows)} بدل 1")
    collapse_shade()

    # ===== C) الكتم من الإشعار =====
    launch()
    time.sleep(8)
    back()
    time.sleep(2)
    shell("input keyevent 3")
    time.sleep(6)
    before = our_notifications(notifications_raw())
    send_message(peer, chat, MSG_3)
    raw = wait_notification(before)
    if not raw:
        fail("C", "إشعار الكتم مجاش")
    else:
        open_shade()
        if tap("كتم", timeout=20, label="C-mute"):
            time.sleep(5)
            screencap("C-muted")
            flags = api(f"/rest/v1/chats?id=eq.{chat}&select=id", "GET", token=me["token"])
            muted = api("/rest/v1/rpc/my_chat_flags", "POST", token=me["token"], body={})
            entry = None
            if isinstance(muted, list):
                for row in muted:
                    if str(row.get("chat_id")) == chat or str(row.get("id")) == chat:
                        entry = row
            log("C mute flags:", json.dumps(entry, ensure_ascii=False) if entry else "no row")
            if entry and entry.get("muted_until"):
                ok("C-mute-saved")
            else:
                fail("C", "الكتم مااتحفظش على السيرفر")
            collapse_shade()
            time.sleep(2)
            before = our_notifications(notifications_raw())
            send_message(peer, chat, "رسالة رابعة بعد الكتم")
            time.sleep(45)
            after = our_notifications(notifications_raw())
            log("C notifications before/after muted message:", before, after)
            if after <= before:
                ok("C-muted-silent")
            else:
                fail("C", "المحادثة المكتومة عملت إشعار")
        else:
            fail("C", "زرار الكتم مش موجود")
    screencap("final")
    try:
        with open(os.path.join(OUT, "logcat.txt"), "w") as f:
            subprocess.run(["adb", "logcat", "-d", "-t", "4000"], stdout=f,
                           stderr=subprocess.DEVNULL, timeout=120)
    except Exception:  # noqa: BLE001
        pass
    log("=== RESULT", "FAIL" if FAILS else "PASS", len(FAILS), "fails")
    for where, why in FAILS:
        log("  -", where, ":", why)
    log("=== end", time.strftime("%F %T"))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # noqa: BLE001
        fail("main", f"استثناء: {e}")
        screencap("exception")
        log("=== RESULT FAIL exception")
    sys.exit(1 if FAILS else 0)
