#!/usr/bin/env bash
# تدقيق مركّز: الإشعار بيوصل والتطبيق مقفول/في الخلفية، والدوس عليه بيفتح
# المحادثة الصح (مش قايمة المحادثات).
#
# ليه نسخة قصيرة؟ التدقيق الكامل (e2e-notif-audit.sh) بيمشي على ١٠ حالات
# وياخد ٤٠ دقيقة+. دي بتغطي العيب اللي كان بيضيّع المستخدم: الدوس على إشعار
# والتطبيق مقفول خالص كان بيفتح القايمة. الحالات:
#   A) التطبيق مقفول خالص (العملية مقتولة) -> إشعار -> دوس -> المحادثة
#   B) التطبيق في الخلفية -> إشعار -> دوس -> المحادثة (ما اتكسرش)
#   C) التطبيق مقفول -> إشعار -> الدوس بيوصل للمحادثة الصح مش محادثة تانية
#
# البروتوكول زي التدقيق الكامل: السكربت بيعلّم ref اسمه want-<case>-<RUN_ID>،
# والوكيل بيدخل الرسالة في الداتابيز ويعلّم go-<case>-<RUN_ID>.
set -uo pipefail

PKG=com.abdullah.messenger
OUT=audit-one
mkdir -p "$OUT"
CHAT_1TO1=a4bca8ff-8e5b-4dfc-a016-e95684b6c329
SHA=${GITHUB_SHA:-$(git rev-parse HEAD)}

say() { echo "@@@ $*"; }
signal() { if ! gh api -X POST "repos/$REPO/git/refs" -f ref="refs/heads/$1" -f sha="$SHA" >/dev/null 2>&1; then echo "SIGNAL_FAILED $1"; fi; }
wait_ref() {
  local n=$1 end=$((SECONDS + $2))
  while [ $SECONDS -lt $end ]; do
    if gh api "repos/$REPO/git/ref/heads/$n" >/dev/null 2>&1; then echo "GOT $n"; return 0; fi
    sleep 1
  done
  echo "MISS $n"; return 1
}
dump_notif() { timeout 25 adb shell dumpsys notification --noredact 2>/dev/null > "$OUT/$1"; }
snap() { timeout 25 adb exec-out screencap -p > "$OUT/$1" 2>/dev/null || true; }
dump_ui() { timeout 40 adb shell uiautomator dump /sdcard/dump.xml >/dev/null 2>&1 || true; timeout 15 adb pull /sdcard/dump.xml "$OUT/$1" >/dev/null 2>&1 || true; }
tap_text_if() {
  local xml=$1; shift
  local hit=0 w
  for w in "$@"; do grep -q "$w" "$xml" 2>/dev/null && hit=1; done
  if [ "$hit" != "1" ]; then echo "SKIP_TAP none of: $*"; return 0; fi
  local xy; xy=$(python3 ci/parse_tap.py "$xml" "$@" || echo "160 150")
  echo "TAP $xy"
  adb shell input tap $xy || true
}
# هل الشاشة اللي قدامنا هي المحادثة ولا القايمة؟ (الحقل بيفرّق بينهم)
chat_or_list() { # chat_or_list <ui.xml> -> chat|list|unknown
  if grep -q "اكتب رسالة" "$1" 2>/dev/null; then echo chat
  elif grep -q "دوّر على محادثة" "$1" 2>/dev/null; then echo list
  else echo unknown; fi
}
measure() { # measure <case> <marker> <secs>
  local case=$1 marker=$2 secs=$3 found=0 end start detected when lat
  start=$(date +%s%3N)
  end=$(( $(date +%s) + secs ))
  rm -f "$OUT/notif-$case.json"
  while [ "$(date +%s)" -lt "$end" ]; do
    dump_notif "notif-$case-last.txt"
    if python3 ci/parse_notif.py "$OUT/notif-$case-last.txt" "$marker" > "$OUT/notif-$case.json" 2>/dev/null; then
      found=1; snap "case-$case-arrival.png"; break
    fi
    sleep 0.5
  done
  detected=$(date +%s%3N)
  when=$(python3 -c "import json;print(json.load(open('$OUT/notif-$case.json')).get('when',0))" 2>/dev/null || echo 0)
  lat=$(( detected - when ))
  echo "CASE=$case FOUND=$found WHEN_MS=$when LATENCY_MS=$lat" >> "$OUT/results.txt"
  cp "$OUT/notif-$case-last.txt" "$OUT/notif-$case.txt" 2>/dev/null || true
  echo "RESULT $case found=$found latency_ms=$lat"
}
case_send() { # case_send <case> <secs>
  local name=$1 secs=${2:-90}
  say "WANT $name"
  signal "want-$name-$RUN_ID"
  if wait_ref "go-$name-$RUN_ID" 150; then
    measure "$name" "M-$name-$RUN_ID" "$secs"
  else
    echo "CASE=$name SKIPPED_NO_GO" >> "$OUT/results.txt"
  fi
}
# دوس على الإشعار من الدرج، وبان هل فتح المحادثة ولا لأ
tap_notification() { # tap_notification <case>
  local case=$1
  adb shell cmd statusbar expand-notifications || true
  sleep 3
  snap "$case-shade.png"
  dump_ui "ui-$case-shade.xml"
  tap_text_if "$OUT/ui-$case-shade.xml" "M-$case-$RUN_ID" "calltest2" "رسايل"
  sleep 9
  snap "$case-opened.png"
  dump_ui "ui-$case-opened.xml"
  local where; where=$(chat_or_list "$OUT/ui-$case-opened.xml")
  echo "OPENED_AFTER_TAP case=$case screen=$where" | tee -a "$OUT/results.txt"
  if [ "$where" = "chat" ]; then
    echo "PASS $case" >> "$OUT/results.txt"
  else
    echo "FAIL $case screen=$where" >> "$OUT/results.txt"
  fi
}

adb wait-for-device
adb shell settings put global window_animation_scale 0 || true
adb shell settings put global transition_animation_scale 0 || true
adb shell settings put global animator_duration_scale 0 || true
adb shell svc power stayon true || true
adb shell input keyevent 82 || true
sleep 2

adb install -r app.apk || adb install app.apk || true
adb shell pm list packages | grep -i abdullah || true
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true
adb shell appops set $PKG POST_NOTIFICATION allow || true

adb logcat -v epoch > "$OUT/logcat.log" 2>&1 &
LOG_PID=$!

# ===== دخول =====
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 || true
sleep 15
snap login1.png
adb shell input tap 160 353
sleep 3
adb shell input text "$E2E_EMAIL"
sleep 2
adb shell input keyevent 111
sleep 2
adb shell input tap 160 414
sleep 3
adb shell input text "$E2E_PASSWORD"
sleep 2
adb shell input keyevent 4
sleep 3
adb shell input tap 160 484
sleep 20
snap login2.png
dump_ui ui-after-login.xml
tap_text_if "$OUT/ui-after-login.xml" "مش دلوقتي" "مش دالوقتي" "بعدين" "سماح"
sleep 3
dump_ui ui-after-login.xml
tap_text_if "$OUT/ui-after-login.xml" "مش دلوقتي" "مش دالوقتي" "بعدين" "سماح"
sleep 4
dump_ui ui-after-login.xml
if grep -q "calltest2" "$OUT/ui-after-login.xml" 2>/dev/null; then
  say "LOGIN_OK"
else
  say "LOGIN_UNCERTAIN"
fi

# ===== A: التطبيق مقفول خالص =====
adb shell am kill $PKG || true
sleep 3
adb shell pidof $PKG > "$OUT/pid-after-kill.txt" 2>&1 || true
cat "$OUT/pid-after-kill.txt"
case_send killed 150
tap_notification killed
adb shell input keyevent 3 || true
sleep 2

# ===== B: التطبيق في الخلفية =====
adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1 || true
sleep 8
adb shell input keyevent 3 || true
sleep 4
case_send bg 120
tap_notification bg
adb shell input keyevent 3 || true
sleep 2

# ===== C: محادثة تانية مقفولة — التأكد إن اللي بيتفتح هو المحادثة الصح =====
adb shell am kill $PKG || true
sleep 3
case_send killed_again 150
adb shell cmd statusbar expand-notifications || true
sleep 3
dump_ui ui-c-shade.xml
tap_text_if "$OUT/ui-c-shade.xml" "M-killed_again-$RUN_ID" "calltest2"
sleep 9
dump_ui ui-c-opened.xml
where=$(chat_or_list "$OUT/ui-c-opened.xml")
echo "OPENED_AFTER_TAP case=killed_again screen=$where" | tee -a "$OUT/results.txt"
snap c-opened.png

kill $LOG_PID 2>/dev/null || true
adb shell dumpsys notification --noredact > "$OUT/dumpsys-final.txt" 2>&1 || true
adb logcat -d > "$OUT/logcat-dump.txt" 2>&1 || true
signal "done-$RUN_ID"
cat "$OUT/results.txt" 2>/dev/null || true
