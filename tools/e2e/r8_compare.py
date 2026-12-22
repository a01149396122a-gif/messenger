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
    # pm list packages -U بيدي الـuid مباشرة وأبسط من dumpsys.
    out = E.shell("pm list packages -U %s" % E.PKG).stdout or ""
    m = re.search(r"uid:(\d+)", out)
    if m:
        return int(m.group(1))
    out2 = E.shell("dumpsys package %s | grep userId" % E.PKG).stdout or ""
    print("UID_RAW %s | %s" % (out.strip(), out2.strip()[:80]), flush=True)
    m2 = re.search(r"userId=(\d+)", out2)
    return int(m2.group(1)) if m2 else None


def mah_for(uid):
    for cmd in ("dumpsys batterystats", "dumpsys batterystats --charged"):
        out = E.shell(cmd).stdout or ""
        for m in re.finditer(r"(?:UID|Uid)\s+u0a(\d+):\s*([\d.]+)", out):
            if int(m.group(1)) + 10000 == uid:
                return float(m.group(2))
        m2 = re.search(r"(?:UID|Uid)\s+%d:\s*([\d.]+)\s*mAh" % uid, out)
        if m2:
            return float(m2.group(1))
        idx = out.find("Estimated power use")
        if idx >= 0:
            print("BATTERY_SNIPPET %s" % out[idx:idx + 500].replace("\n", " | "), flush=True)
    return None


def label_of(path):
    return "nor8" if "nor8" in os.path.basename(path) else "r8"


def cpu_ms(uid):
    """وقت معالج الـuid بالمللي ثانية من /proc/uid_cputime (ميكروثانية)."""
    if uid is None:
        return None
    out = E.shell("cat /proc/uid_cputime/show_uid_stat | grep '^%d:'" % uid).stdout or ""
    m = re.search(r"^%d:\s*(\d+)\s+(\d+)" % uid, out.strip())
    if m:
        return int((int(m.group(1)) + int(m.group(2))) / 1000)
    bs = E.shell("dumpsys batterystats").stdout or ""
    m2 = re.search(r"CPU: user ([\d.]+)s? system ([\d.]+)", bs)
    if m2:
        return int((float(m2.group(1)) + float(m2.group(2))) * 1000)
    print("CPU_RAW %s" % out.strip()[:120], flush=True)
    return None


def pss_kb():
    out = E.shell("dumpsys meminfo %s" % E.PKG).stdout or ""
    m = re.search(r"TOTAL\s+(\d+)", out)
    if not m:
        print("PSS_RAW %s" % out.strip().replace("\n", " | ")[:200], flush=True)
    return int(m.group(1)) if m else None


def cold_start():
    """بدء بارد: am start -W -S، ولو مفيش TotalTime نقرأ «Displayed» من اللوج."""
    times = []
    raw = []
    for i in range(COLD_RUNS):
        E.shell("logcat -c")
        E.shell("am force-stop %s" % E.PKG)
        time.sleep(2)
        out = E.shell("am start -W -n %s/.MainActivity" % E.PKG, timeout=120)
        text = (out.stdout or "") + (out.stderr or "")
        if i == 0:
            print("COLD_FULL %s" % text.replace("\n", " ~ "), flush=True)
        t = None
        m = re.search(r"TotalTime:\s*(\d+)", text)
        if not m:
            # API 34: مع LaunchState UNKNOWN مفيش TotalTime، لكن WaitTime موجود.
            m = re.search(r"WaitTime:\s*(\d+)", text)
        if m:
            t = int(m.group(1))
        else:
            time.sleep(1)
            lg = E.shell("logcat -d | grep -i Displayed | tail -5").stdout or ""
            m2 = re.search(
                r"Displayed %s/[^:]*: \+(\d+)s(\d+)ms" % re.escape(E.PKG), lg
            )
            if m2:
                t = int(m2.group(1)) * 1000 + int(m2.group(2))
        raw.append(text.replace("\n", " | ")[:140])
        if t is not None:
            times.append(t)
        time.sleep(3)
    if not times:
        print("COLD_RAW %s" % raw[:2], flush=True)
    times.sort()
    med = times[len(times) // 2] if times else None
    return times, med


def measure(apk, label, rounds=2):
    print("== %s (%s)" % (label, apk), flush=True)
    r = E.shell("pm uninstall %s" % E.PKG)
    inst = E.adb("install", "-r", apk, timeout=300)
    ok = "Success" in ((inst.stdout or "") + (inst.stderr or ""))
    print("INSTALL %s %s" % (label, "OK" if ok else "FAIL"), flush=True)
    if not ok:
        return {"label": label, "install": False}
    E.shell("pm grant %s android.permission.POST_NOTIFICATIONS" % E.PKG)
    uid = uid_of()
    # دورين: الأول بيسخّن dexopt/JIT في المحاكي، والتاني هو اللي بنقارن بيه.
    cold_rounds = []
    for rnd in range(rounds):
        times, med = cold_start()
        cold_rounds.append((times, med))
        print("COLD %s round%d times=%s median=%s" % (label, rnd + 1, times, med), flush=True)
    # المحاكي بيقول "Computed drain: 0" في batterystats، فمفيش mAh يتقاس.
    # بدالها: وقت المعالج الفعلي للعملية + الذاكرة، وده اللي بيفرق في البطارية.
    mah = mah_for(uid) if uid else None
    E.shell("dumpsys batterystats --reset")
    time.sleep(2)
    E.launch()
    time.sleep(3)
    cpu0 = cpu_ms(uid)
    time.sleep(BATTERY_SECONDS)
    cpu1 = cpu_ms(uid)
    pss = pss_kb()
    E.screencap("idle-%s" % label)
    cpu = (cpu1 - cpu0) if (cpu0 is not None and cpu1 is not None) else None
    print(
        "IDLE %s uid=%s cpu_ms=%s pss_kb=%s mah=%s over %ds"
        % (label, uid, cpu, pss, mah, BATTERY_SECONDS),
        flush=True,
    )
    return {
        "label": label,
        "install": True,
        "cold_rounds": cold_rounds,
        "cpu": cpu,
        "pss": pss,
        "mah": mah,
    }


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
    pairs = [(apks[0], label_of(apks[0])), (apks[1], label_of(apks[1]))]
    # COMPARE_ORDER=nor8-first بيعكس الترتيب عشان نتأكد إن الفرق مش من سخونة المحاكي.
    if os.environ.get("COMPARE_ORDER") == "nor8-first":
        pairs.reverse()
    print("ORDER %s" % [p[1] for p in pairs], flush=True)
    rows = []
    for apk, label in pairs:
        rows.append(measure(apk, label))
    rows.sort(key=lambda r: 0 if r["label"] == "r8" else 1)
    lines = [
        "label install round1_times round1_median round2_times round2_median cpu_ms_%ds pss_kb"
        % BATTERY_SECONDS
    ]
    for r in rows:
        rounds = r.get("cold_rounds") or []
        r1 = rounds[0] if len(rounds) > 0 else ([], None)
        r2 = rounds[1] if len(rounds) > 1 else ([], None)
        lines.append(
            "%s %s %s %s %s %s %s %s"
            % (
                r["label"],
                r.get("install"),
                ",".join(str(t) for t in r1[0]),
                r1[1],
                ",".join(str(t) for t in r2[0]),
                r2[1],
                r.get("cpu"),
                r.get("pss"),
            )
        )
    text = "\n".join(lines)
    with open(os.path.join(OUT, "compare.txt"), "w", encoding="utf-8") as f:
        f.write(text + "\n")
    print("COMPARE_TABLE\n" + text, flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
