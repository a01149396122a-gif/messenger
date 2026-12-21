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


def log(*a):
    s = " ".join(str(x) for x in a)
    print(s, flush=True)
    LOG.write(s + "\n")


def fail(where, why):
    FAILS.append((where, why))
    log(f"RESULT FAIL [{where}] {why}")


def ok(where):
    log(f"RESULT PASS [{where}]")


# ---------- adb ----------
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
            }
        )
    return out


def find(ns, needle):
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
    time.sleep(0.6)


def clear_field():
    shell("input keyevent KEYCODE_MOVE_END")
    for _ in range(60):
        shell("input keyevent KEYCODE_DEL")
    time.sleep(0.4)


def edit_fields():
    ns = nodes(ui("fields"))
    return sorted([n for n in ns if "EditText" in n["c"]], key=lambda n: (n["y1"], n["x1"]))


def fill(index, value, fields=None):
    f = fields if fields is not None else edit_fields()
    if index >= len(f):
        log(f"FAIL fill index {index}: only {len(f)} fields")
        return False
    tap_xy(f[index]["x"], f[index]["y"], f"field{index}")
    clear_field()
    type_text(value)
    return True


def hide_kb():
    shell("input keyevent 4")
    time.sleep(0.8)


def back():
    shell("input keyevent 4")
    time.sleep(1.5)


def launch():
    shell(f"am force-stop {PKG}")
    shell(f"monkey -p {PKG} -c android.intent.category.LAUNCHER 1")
    time.sleep(6)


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
    f = composer_field()
    w, _ = screen_size()
    if not f:
        return False
    tap_xy(w - 60, f["y"], "send")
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
    ns = nodes(ui("fab"))
    w, h = screen_size()
    cands = [n for n in ns if n["x"] > w * 0.65 and n["y"] > h * 0.65]
    if not cands:
        return False
    n = sorted(cands, key=lambda c: -c["y"])[0]
    tap_xy(n["x"], n["y"], "fab")
    return True


TINY_JPEG_B64 = (
    "/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0a"
    "HBwcJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPDs0NDT/wAALCAABAAEBAREA/8QAFAABAQAAAAAA"
    "AAAAAAAAAAAAAAv/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/a"
    "AAwDAQACEQMRAD8AmAA/9k="
)


def make_media():
    tiny = os.path.join(OUT, "tiny.jpg")
    with open(tiny, "wb") as f:
        f.write(base64.b64decode(TINY_JPEG_B64))
    big = os.path.join(OUT, "big60.jpg")
    with open(big, "wb") as f:
        f.write(open(tiny, "rb").read())
        f.seek(60 * 1024 * 1024)
        f.write(b"\0")
    log("media bytes:", os.path.getsize(tiny), os.path.getsize(big))
    clip = os.path.join(OUT, "clip.mp4")
    r = subprocess.run(["ffmpeg", "-y", "-f", "lavfi", "-i", "testsrc=size=480x640:rate=15", "-t", "10", "-b:v", "5M", "-pix_fmt", "yuv420p", clip], capture_output=True, text=True)
    log("ffmpeg clip rc", r.returncode)
    shell("mkdir -p /sdcard/Pictures /sdcard/Download /sdcard/Movies")
    adb("push", tiny, "/sdcard/Pictures/e2e.jpg")
    adb("push", big, "/sdcard/Download/big60.jpg")
    if os.path.exists(clip):
        adb("push", clip, "/sdcard/Movies/e2e.mp4")
        shell("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Movies/e2e.mp4")
    shell("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Pictures/e2e.jpg")
    shell("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/big60.jpg")


def at_chat_list():
    return find(nodes(ui("cl")), "دوّر على محادثة") is not None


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


def login_or_signup(email, password, username, name, tag):
    if not wait_for("الإيميل", timeout=25, tag=tag + "-signin"):
        fail(tag, "شاشة الدخول مش ظاهرة")
        return False
    screencap(tag + "-signin")
    f = edit_fields()
    if len(f) >= 2:
        fill(0, email, f)
        fill(1, password, f)
        hide_kb()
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
    if len(f) < 4:
        fail(tag, f"حقول التسجيل {len(f)} مش 4")
        screencap(tag + "-signup-fields")
        return False
    fill(0, name, f)
    fill(1, username, f)
    fill(2, email, f)
    fill(3, password, f)
    hide_kb()
    screencap(tag + "-signup-filled")
    tap("إنشاء حساب", timeout=10, label=tag + "-create")
    time.sleep(10)
    screencap(tag + "-after-signup")
    dismiss_system_dialogs()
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
        tap("محادثة جديدة", timeout=12, label="newchat")
        if not wait_for("اسم المستخدم", timeout=15):
            fail(where, "شيت المحادثة الجديدة مش فتح")
            return
        fill(0, PEER_USER)
        hide_kb()
        tap("افتح", timeout=10, label="open")
        if not wait_for("اكتب رسالة", timeout=25):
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
        if not wait_for("اكتب رسالة", timeout=25):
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

def sc_demo():
    where = "DEMO"
    try:
        if not back_to_chat_list():
            fail(where, "not on chat list before logout")
            return
        logout()
        wait_for("الإيميل", timeout=20, tag="demo-signin")
        rec = demo_record_start()
        try:
            f = edit_fields()
            if len(f) >= 2:
                fill(0, EMAIL, f)
                fill(1, PASSWORD, f)
                hide_kb()
            time.sleep(1)
            tap("دخول", timeout=10, label="demo-login")
            wait_for("دوّر على محادثة", timeout=30, tag="demo-list")
            time.sleep(2)
            screencap("demo-1-list")
            open_chat()
            time.sleep(2)
            screencap("demo-2-chat")
            f = composer_field()
            if f:
                tap_xy(f["x"], f["y"], "composer")
                type_text("hello from the emulator")
                time.sleep(1)
                tap_send()
                time.sleep(3)
                screencap("demo-3-sent")
            tap_attach()
            if tap("ملصق", timeout=10, label="demo-sticker"):
                time.sleep(4)
                screencap("demo-4-stickers")
                ns = nodes(ui("stickers"))
                imgs = [n for n in ns if n["y"] > 400]
                if imgs:
                    tap_xy(imgs[0]["x"], imgs[0]["y"], "sticker-1")
                time.sleep(3)
                screencap("demo-5-sticker-sent")
        finally:
            demo_record_stop(rec)
        ok(where)
    except Exception as e:  # noqa: BLE001
        fail(where, "exception: %s" % e)
        screencap("demo-exception")

def sc_demo2():
    where = "DEMO2"
    try:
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
