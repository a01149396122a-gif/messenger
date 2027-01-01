#!/usr/bin/env python3
"""Cold launches for one variant: am start -W + [boot] lines from logcat."""
import os
import re
import subprocess
import sys
import time

OUT = os.environ.get("BOOT_OUT", "boot-artifacts")
PKG = "com.abdullah.messenger"
ACT = PKG + "/.MainActivity"
VARIANT = sys.argv[1] if len(sys.argv) > 1 else "baseline"
N = int(os.environ.get("BOOT_LAUNCHES", "10"))
os.makedirs(OUT, exist_ok=True)


def sh(cmd, timeout=180):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=timeout)


def log(*a):
    print(*a, flush=True)

boot_log = os.path.join(OUT, "boot_%s.txt" % VARIANT)
start_log = os.path.join(OUT, "am_start_%s.txt" % VARIANT)
totals = []
waits = []
sh("adb logcat -c")
sh("adb shell am force-stop %s" % PKG)
sh("adb shell am start -W -n %s" % ACT)
time.sleep(6)
sh("adb logcat -c")
log("warmup done")

with open(boot_log, "w") as bf, open(start_log, "w") as sf:
    sf.write("# variant=%s launches=%d\n" % (VARIANT, N))
    for i in range(1, N + 1):
        sh("adb shell am force-stop %s" % PKG)
        time.sleep(3)
        r = sh("adb shell am start -W -n %s" % ACT)
        out = r.stdout + r.stderr
        total = re.search(r"TotalTime:\s*(\d+)", out)
        wait = re.search(r"WaitTime:\s*(\d+)", out)
        if total:
            totals.append(int(total.group(1)))
        if wait:
            waits.append(int(wait.group(1)))
        sf.write("run %02d TotalTime=%s WaitTime=%s\n" % (
            i, total.group(1) if total else "?", wait.group(1) if wait else "?"))
        sf.flush()
        time.sleep(4)
        lg = sh("adb logcat -d")
        lines = [l for l in (lg.stdout or "").splitlines() if "[boot]" in l]
        bf.write("### launch %02d\n" % i)
        for l in lines:
            bf.write(l + "\n")
        bf.flush()
        sh("adb logcat -c")
        log("launch", i, "TotalTime", total.group(1) if total else "?")

def stats(v):
    if not v:
        return "n=0"
    v = sorted(v)
    return "n=%d median=%d min=%d max=%d" % (len(v), v[len(v)//2], v[0], v[-1])

summary = os.path.join(OUT, "summary_%s.txt" % VARIANT)
with open(summary, "w") as f:
    f.write("variant=%s\nTotalTime: %s\nWaitTime: %s\npkg=%s\n" % (VARIANT, stats(totals), stats(waits), PKG))
log(open(summary).read())
