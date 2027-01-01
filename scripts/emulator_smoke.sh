#!/usr/bin/env bash
# فحص دخاني على محاكي أندرويد حقيقي — التطبيق يفتح، أول فريم يرسم،
# مفيش استثناء. من غير أي حساب أو سر.
#
# ليه ملف مش سكربت inline في الـworkflow: `reactivecircus/android-emulator-runner`
# بينفّذ الـ`script` **سطر سطر في `sh -c` منفصل**، فالمتغيّرات مش بتعيش من
# سطر لسطر. اتقاس فعلًا:
#   [command]/usr/bin/sh -c OUT="${GITHUB_WORKSPACE:-$PWD}/emulator-smoke"
#   [command]/usr/bin/sh -c echo "OUT=[$OUT]"
#   OUT=[]
#   mkdir: cannot create directory '': No such file or directory
# ملف واحد بيتنفّذ في شيل واحد = مفيش المشكلة دي.
set -uo pipefail

OUT="${GITHUB_WORKSPACE:-$PWD}/emulator-smoke"
echo "GITHUB_WORKSPACE=[${GITHUB_WORKSPACE:-}] PWD=[$PWD]"
echo "OUT=[$OUT]"
mkdir -p "$OUT"

adb devices | tee "$OUT/devices.txt"

# نبضة كل دقيقة: آخر تشغيل قعد ١٥+ دقيقة على تست واحد، ومن غير نبضة
# مفيش طريقة نعرف هو واقف فين (بناء؟ تثبيت؟ تشغيل؟). النبضة بتطبع
# الأجهزة والعملية اللي شغالة، وبتقفل مع السكربت.
(
  while true; do
    sleep 60
    echo "--- heartbeat $(date -u +%H:%M:%S) ---"
    adb devices || true
    ps -eo pid,etime,comm | grep -E 'flutter|dart|gradle|emulator' | grep -v grep || true
  done
) &
HB=$!
trap 'rc=$?; kill "$HB" 2>/dev/null || true; if [ "$rc" -ne 0 ] && [ -f "$OUT/smoke.log" ]; then echo "::group::آخر ٥٠ سطر قبل الخروج ($rc)"; tail -50 "$OUT/smoke.log"; echo "::endgroup::"; fi' EXIT

# --reporter expanded: بنشوف كل خطوة في اللوج مش نقطة بتلف.
# السقف **٩٠٠ ثانية** (كان ٤٢٠): تشغيل ٩ خلّص بـ`flutter test exit=124` والساعة
# ٧ دقايق خلصت والـGradle لسه بيبني `:app` — البناء لوحده ٣٣٠ ثانية بكاش
# دافي، وهنا الكاش بارد. ٤٢٠ كانت بتقتل قبل ما التست يبدأ أصلًا.
# `SMOKE_VERBOSE=1` بيطبع كل خطوة في flutter_tools عشان نعرف هو مستني إيه.
VERBOSE_FLAG=""
if [ "${SMOKE_VERBOSE:-0}" = "1" ]; then VERBOSE_FLAG="--verbose"; fi
timeout 900 flutter test integration_test/smoke_boot_test.dart \
  -d emulator-5554 --reporter expanded $VERBOSE_FLAG > "$OUT/smoke.log" 2>&1
rc=$?
echo "flutter test exit=$rc"
cat "$OUT/smoke.log"

adb -s emulator-5554 exec-out screencap -p > "$OUT/smoke.png" 2>/dev/null || true
adb -s emulator-5554 logcat -d -t 400 > "$OUT/logcat.txt" 2>/dev/null || true
ls -l "$OUT" || true

exit "$rc"
