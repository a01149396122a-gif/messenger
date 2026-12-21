#!/usr/bin/env python3
"""مقارنة البدء البارد والبطارية: نسخة R8 مقابل نسخة من غير تصغير.

بياخد مسارين APK، وبيقيس لكل واحدة:
  • البدء البارد: am start -W خمس مرات بعد force-stop، والوسيط TotalTime.
  • البطارية: dumpsys batterystats بعد 180 ثانية تشغيل في المقدمة (تقدير
    المحاكي، مش بطارية حقيقية).

الاستخدام: python3 tools/e2e/r8_compare.py a.apk b.apk
"""
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import android_e2e as E  # noqa: E402

OUT = os.path.abspath("r8-compare")
os.makedirs(OUT, exist_ok=True)
E.OUT = OUT

COLD_RUNS = 5
BATTERY_SECONDS = 180
QUIET = (
    "com.google.android.apps.photos",
    "com.google.android.gm",
    "com.google.android.youtube",
    "com.google.android.apps.maps",
    "com.google.android.googlequicksearchbox",
    "com.google.android.apps.docs",
)


def quiet_emulator():
    for pkg in QUIET:
        E.shell("pm disable-user --user 0 %s" % pkg)
    E.shell("settings put global zen_mode 1")
    E.shell("settings put global window_animation_scale 0")
    E.shell("settings put global transition_animation_scale 0")
    E.shell("settings put global animator_duration_scale 0")


def uid_of():
    out = E.shell("dumpsys package %s | grep -m1 userId=" % E.PKG).stdout or ""
    m = re.search(r"userId=(\d+)", out)
    return int(m.group(1)) if m else None


def mah_for(uid):
    out = E.shell("dumpsys batterystats").stdout or ""
    for m in re.finditer(r"UID u0a(\d+): ([\d.]+) mAh", out):
        if int(m.group(1)) + 10000 == uid:
            return float(m.group(2))
    m = re.search(r"UID %d: ([\d.]+) mAh" % uid, out)
    return float(m.group(1)) if m else None


def cold_start():
    times = []
    for _ in range(COLD_RUNS):
        E.shell("am force-stop %s" % E.PKG)
        time.sleep(2)
        out = E.shell("am start -W -n %s/.MainActivity" % E.PKG, timeout=120).stdout or ""
        m = re.search(r"TotalTime: (\d+)", out)
        if m:
            times.append(int(m.group(1)))
        time.sleep(2)
    times.sort()
    med = times[len(times) // 2] if times else None
    return times, med


def measure(apk, label):
    print("== %s (%s)" % (label, apk), flush=True)
    r = E.shell("pm uninstall %s" % E.PKG)
    inst = E.adb("install", "-r", apk, timeout=300)
    ok = "Success" in ((inst.stdout or "") + (inst.stderr or ""))
    print("INSTALL %s %s" % (label, "OK" if ok else "FAIL"), flush=True)
    if not ok:
        return {"label": label, "install": False}
    E.shell("pm grant %s android.permission.POST_NOTIFICATIONS" % E.PKG)
    uid = uid_of()
    times, med = cold_start()
    print("COLD %s times=%s median=%s" % (label, times, med), flush=True)
    E.shell("dumpsys batterystats --reset")
    time.sleep(2)
    E.launch()
    time.sleep(BATTERY_SECONDS)
    E.screencap("battery-%s" % label)
    mah = mah_for(uid) if uid else None
    print("BATTERY %s uid=%s mAh=%s over %ds" % (label, uid, mah, BATTERY_SECONDS), flush=True)
    return {"label": label, "install": True, "cold": times, "median": med, "mah": mah}


def main():
    apks = sys.argv[1:]
    if len(apks) != 2:
        print("usage: r8_compare.py <apk-a> <apk-b>")
        return 1
    E.adb("wait-for-device", timeout=300)
    for _ in range(60):
        if "1" in (E.shell("getprop sys.boot_completed").stdout or ""):
            break
        time.sleep(3)
    E.shell("wm dismiss-keyguard")
    E.shell("input keyevent 82")
    quiet_emulator()
    rows = []
    for apk, label in ((apks[0], "r8"), (apks[1], "nor8")):
        rows.append(measure(apk, label))
    lines = ["label install cold_times median_ms battery_mAh_%ds" % BATTERY_SECONDS]
    for r in rows:
        lines.append(
            "%s %s %s %s %s"
            % (
                r["label"],
                r.get("install"),
                ",".join(str(t) for t in r.get("cold") or []),
                r.get("median"),
                r.get("mah"),
            )
        )
    text = "\n".join(lines)
    with open(os.path.join(OUT, "compare.txt"), "w", encoding="utf-8") as f:
        f.write(text + "\n")
    print("COMPARE_TABLE\n" + text, flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
