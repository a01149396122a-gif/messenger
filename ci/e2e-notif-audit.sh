#!/usr/bin/env bash
# Audit: every notification case, measured on a real Android system (emulator with
# Google Play services, so FCM is the real FCM path).
#
# The script drives the device; the agent inserts the messages from the database
# side, one per case, through a tiny handshake (want-<case> / go-<case> refs) so
# each message lands while the device is in the state that case is testing.
set -uo pipefail

PKG=com.abdullah.messenger
OUT=audit-out
mkdir -p "$OUT"
CHAT_1TO1=a4bca8ff-8e5b-4dfc-a016-e95684b6c329
CHAT_GROUP=2dd51768-77bb-4551-99a2-a6eeb211b044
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
tap_xy() { adb shell input tap "$1" "$2" || true; }
tap_text_if() { # tap_text_if <xml> <text...>
  local xml=$1; shift
  local hit=0 w
  for w in "$@"; do grep -q "$w" "$xml" 2>/dev/null && hit=1; done
  if [ "$hit" != "1" ]; then echo "SKIP_TAP none of: $*"; return 0; fi
  local xy; xy=$(python3 ci/parse_tap.py "$xml" "$@" || echo "160 150")
  echo "TAP $xy"
  adb shell input tap $xy || true
}
skew() {
  local h d
  h=$(date +%s%3N)
  d=$(adb shell date +%s%3N 2>/dev/null | tr -d '\r')
  echo "host_ms=$h device_ms=$d delta_ms=$((d - h))" >> "$OUT/clock-skew.txt"
}

# measure <case> <marker> <expect yes|no> <seconds>
# ===== دخول =====
# الحقول بتتحدد من شجرة الواجهة مش بإحداثيات ثابتة (الإحداثيات كانت بتضرب
# في الفراغ لما التصميم يتحرك)، و«دخول» ظاهر مرتين في الشاشة (تاب فوق وزر
# تحت) — بنضغط آخر واحد.
login_once() {
  local tag=$1 xy
  # ١) الإيميل: الحقل الأول. بنفضّي الحقل الأول (محاولة تانية ممكن تلاقي
  #    نص قديم) وبعدها بنكتب.
  dump_ui "ui-login-$tag.xml"
  xy=$(python3 ci/parse_field.py "$OUT/ui-login-$tag.xml" 0); echo "EMAIL_FIELD $xy"
  adb shell input tap $xy; sleep 2
  adb shell "input keyevent 123; for i in \$(seq 1 60); do input keyevent 67; done"; sleep 1
  adb shell input text "$E2E_EMAIL"; sleep 2
  adb shell input keyevent 111; sleep 2
  # ٢) كلمة السر: **بعد** ما نقرا الشجرة تاني. لما الكيبورد يفتح/يقفل
  #    الحقول بتتحرك لفوق ~٩٠ بكسل، فالإحداثي القديم كان بيرجع على حقل
  #    الإيميل والنص بيتكتب فوقه (ده اللي كان بيخلي الدخول يفشل).
  dump_ui "ui-login-b-$tag.xml"
  xy=$(python3 ci/parse_field.py "$OUT/ui-login-b-$tag.xml" 1); echo "PASS_FIELD $xy"
  adb shell input tap $xy; sleep 2
  adb shell "input keyevent 123; for i in \$(seq 1 60); do input keyevent 67; done"; sleep 1
  adb shell input text "$E2E_PASSWORD"; sleep 2
  adb shell input keyevent 111; sleep 2
  # ٣) الزر: «دخول» في الشجرة مرتين — تاب فوق (غير قابل للدوس) وزر تحت.
  #    الزر ساعات تحت الشاشة (الشاشة ٣٢٠×٦٤٠ والكيبورد بياكل نصها)، فبنقفل
  #    الكيبورد ونسحب لتحت الأول وبعدين نقرا شجرة جديدة.
  adb shell input keyevent 4; sleep 2
  adb shell input swipe 160 400 160 220 300; sleep 2
  dump_ui "ui-login2-$tag.xml"
  xy=$(python3 ci/parse_tap_last.py "$OUT/ui-login2-$tag.xml" "دخول" "تسجيل الدخول"); echo "LOGIN_BUTTON $xy"
  adb shell input tap $xy
  sleep 20
  dump_ui "ui-after-login.xml"
  tap_text_if "$OUT/ui-after-login.xml" "مش دلوقتي" "مش دالوقتي" "بعدين" "سماح" "تمام"
  sleep 3
  dump_ui "ui-after-login.xml"
  tap_text_if "$OUT/ui-after-login.xml" "مش دلوقتي" "مش دالوقتي" "بعدين" "سماح"
  sleep 4
  dump_ui "ui-after-login.xml"
  # الدخول نجح لما شاشة الدخول تختفي (زر «الدخول بجوجل» مش موجود) والقايمة
  # تبان. التحقق القديم كان بيدوّر على نص حقل البحث، وهو مش دايمًا في شجرة
  # الواجهة — فكان بيعتبر الدخول فاشل بعد ما ينجح، والمحاولة التانية كانت
  # بتقلب الشاشة على حوارات جوجل.
  if ! grep -q "الدخول بجوجل" "$OUT/ui-after-login.xml" 2>/dev/null; then
    say "LOGIN_OK"
    return 0
  fi
  say "LOGIN_UNCERTAIN"
  return 1
}

measure() {
  local case=$1 marker=$2 expect=$3 secs=$4
  local start detected when lat found=0
  start=$(date +%s%3N)
  local end=$(( $(date +%s) + secs ))
  rm -f "$OUT/notif-$case.json"
  dump_notif "notif-$case-base.txt"
  local base
  base=$(grep -c 'pkg=com.abdullah.messenger' "$OUT/notif-$case-base.txt" 2>/dev/null || true)
  base=${base:-0}
  echo "BASE $case = $base" >> "$OUT/results.txt"
  while [ "$(date +%s)" -lt "$end" ]; do
    dump_notif "notif-$case-last.txt"
    if python3 ci/parse_notif.py "$OUT/notif-$case-last.txt" "$marker" > "$OUT/notif-$case.json" 2>/dev/null; then
      found=1
      snap "case-$case-arrival.png"
      break
    fi
    # المعاينة مقفولة = الجسم «رسالة جديدة» من غير الماركر. الإشعار نفسه
    # موجود، فبنحسب عدد إشعارات التطبيق في الدرج: زيادة = إشعار وصل.
    now=$(grep -c 'pkg=com.abdullah.messenger' "$OUT/notif-$case-last.txt" 2>/dev/null || true)
    now=${now:-0}
    if [ "$now" -gt "$base" ]; then
      found=1
      echo "FOUND_BY_COUNT $case base=$base now=$now" >> "$OUT/results.txt"
      snap "case-$case-arrival.png"
      break
    fi
    sleep 0.5
  done
  detected=$(date +%s%3N)
  when=$(python3 -c "import json;print(json.load(open('$OUT/notif-$case.json')).get('when',0))" 2>/dev/null || echo 0)
  lat=$(( detected - when ))
  echo "CASE=$case EXPECT=$expect FOUND=$found POLL_START_MS=$start DETECTED_MS=$detected WHEN_MS=$when LATENCY_MS=$lat" >> "$OUT/results.txt"
  cp "$OUT/notif-$case-last.txt" "$OUT/notif-$case.txt" 2>/dev/null || true
  echo "RESULT $case found=$found latency_ms=$lat"
}

case_send() { # case_send <case> <expect> <seconds>
  local name=$1 expect=$2 secs=${3:-90}
  say "WANT $name"
  signal "want-$name-$RUN_ID"
  if wait_ref "go-$name-$RUN_ID" 120; then
    measure "$name" "M-$name-$RUN_ID" "$expect" "$secs"
  else
    echo "CASE=$name SKIPPED_NO_GO" >> "$OUT/results.txt"
  fi
}

adb wait-for-device
adb shell settings put global window_animation_scale 0 || true
adb shell settings put global transition_animation_scale 0 || true
adb shell settings put global animator_duration_scale 0 || true
adb shell svc power stayon true || true
adb shell input keyevent 82 || true
sleep 2
skew

adb install -r app.apk || adb install app.apk || true
adb shell pm list packages | grep -i abdullah || true
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true
adb shell appops set $PKG POST_NOTIFICATION allow || true
adb shell dumpsys package $PKG > "$OUT/package.txt" 2>&1 || true
adb shell dumpsys notification --noredact > "$OUT/dumpsys-initial.txt" 2>&1 || true

adb logcat -b events -v epoch > "$OUT/events.log" 2>&1 &
EVENTS_PID=$!
adb logcat -v epoch > "$OUT/logcat.log" 2>&1 &
LOG_PID=$!

# ===== login =====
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
dump_ui ui-battery.xml
tap_text_if "$OUT/ui-battery.xml" "مش دلوقتي" "مش دالوقتي" "بعدين" "سماح"
sleep 3
dump_ui ui-battery.xml
tap_text_if "$OUT/ui-battery.xml" "مش دلوقتي" "مش دالوقتي" "بعدين" "سماح"
sleep 4
snap login3.png
dump_ui ui-after-login.xml
if grep -q "calltest2" "$OUT/ui-after-login.xml" 2>/dev/null; then
  say "LOGIN_OK"
else
  say "LOGIN_UNCERTAIN - retrying the login taps once"
  adb shell input tap 160 353; sleep 2
  adb shell input text "$E2E_EMAIL"; sleep 2
  adb shell input keyevent 111; sleep 2
  adb shell input tap 160 414; sleep 2
  adb shell input text "$E2E_PASSWORD"; sleep 2
  adb shell input keyevent 4; sleep 2
  adb shell input tap 160 484; sleep 20
  dump_ui ui-after-login.xml
  tap_text_if "$OUT/ui-after-login.xml" "مش دلوقتي" "بعدين" "سماح"
  sleep 3
  snap login4.png
fi
skew

# ===== case 1: foreground, chat list =====
adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1 || true
sleep 6
adb shell input keyevent 4 || true
sleep 2
adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1 || true
sleep 4
dump_ui ui-case1.xml
snap case1-before.png
case_send fg_list yes 90
dump_notif notif-case1-after.txt
snap case1-after.png

# ===== case 2: foreground, the chat itself open =====
tap_text_if "$OUT/ui-case1.xml" "calltest2"
sleep 6
snap case2-chat-open.png
dump_ui ui-case2.xml
case_send fg_chat no 45
snap case2-after.png
adb shell input keyevent 4 || true
sleep 2

# ===== case 3: background =====
adb shell input keyevent 3 || true
sleep 4
dump_ui ui-case3.xml
case_send bg yes 90
snap case3-after.png

# ===== case 4: app killed (process gone, not force-stopped) =====
adb shell am kill $PKG || true
sleep 3
adb shell pidof $PKG > "$OUT/pid-after-kill.txt" 2>&1 || true
cat "$OUT/pid-after-kill.txt"
case_send killed yes 150
adb shell cmd statusbar expand-notifications || true
sleep 3
snap case4-shade.png
dump_ui ui-case4-shade.xml
tap_text_if "$OUT/ui-case4-shade.xml" "M-killed-$RUN_ID" "calltest2"
sleep 10
snap case4-opened.png
dump_ui ui-case4-opened.xml
adb shell dumpsys activity activities | grep -i mResumedActivity > "$OUT/case4-resumed.txt" 2>&1 || true

# ===== case 5: screen off (not dozing) =====
adb shell input keyevent 3 || true
sleep 3
adb shell input keyevent 26 || true
sleep 5
adb shell dumpsys power | grep -i "mWakefulness=" > "$OUT/power-before-case5.txt" 2>&1 || true
case_send screen_off yes 150
adb shell input keyevent 26 || true
sleep 2
adb shell input keyevent 82 || true
sleep 3
snap case5-lockscreen.png
adb shell cmd statusbar expand-notifications || true
sleep 2
snap case5-shade.png

# ===== case 6: Doze (screen off, battery unplugged, forced idle) =====
adb shell cmd statusbar collapse || true
adb shell input keyevent 26 || true
sleep 3
adb shell dumpsys battery unplug || true
adb shell dumpsys deviceidle force-idle || true
sleep 25
adb shell dumpsys deviceidle get deep > "$OUT/doze-state.txt" 2>&1 || true
adb shell dumpsys deviceidle > "$OUT/deviceidle-before-case6.txt" 2>&1 || true
cat "$OUT/doze-state.txt"
case_send doze yes 200
adb shell dumpsys deviceidle unforce || true
adb shell dumpsys battery reset || true
sleep 3
adb shell input keyevent 26 || true
sleep 2
adb shell input keyevent 82 || true
sleep 3

# ===== case 7: muted chat (muted server-side before the message) =====
adb shell input keyevent 3 || true
sleep 4
case_send muted no 60

# ===== case 8: unmuted again =====
case_send unmuted yes 90
dump_notif notif-case8-after.txt

# ===== case 9: a second chat (group) while the 1:1 notification is still up =====
case_send group yes 90
dump_notif notif-case9-after.txt
snap case9-both.png

# ===== case 10: chat open, then home, then a message in that chat =====
adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1 || true
sleep 6
dump_ui ui-case10-list.xml
tap_text_if "$OUT/ui-case10-list.xml" "calltest2"
sleep 6
snap case10-chat-open.png
adb shell input keyevent 3 || true
sleep 5
dump_ui ui-case10-home.xml
case_send bg_after_chat yes 90
snap case10-after.png

# ===== final dumps =====
adb shell dumpsys notification --noredact > "$OUT/dumpsys-final.txt" 2>&1 || true
adb shell cmd statusbar expand-notifications || true
sleep 2
snap shade-final.png
dump_ui ui-shade-final.xml
adb shell dumpsys deviceidle > "$OUT/deviceidle-final.txt" 2>&1 || true
adb shell settings list secure > "$OUT/settings-secure.txt" 2>&1 || true
adb shell cmd notification get_notification_channels 2>/dev/null > "$OUT/channels-cmd.txt" || true
kill $EVENTS_PID $LOG_PID 2>/dev/null || true
sleep 2
adb logcat -d > "$OUT/logcat-dump.txt" 2>&1 || true
skew
signal "done-$RUN_ID"
ls -l "$OUT"
cat "$OUT/results.txt" 2>/dev/null || true
