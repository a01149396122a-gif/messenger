#!/usr/bin/env bash
# Third pass, clock-driven (no ref handshakes): the agent inserts the messages at
# fixed absolute times, the device follows the same timeline.
#   T0        = AUDIT_T0 (UTC, e.g. 2026-12-21T10:30:00Z)
#   T0-45s    open the 1:1 chat
#   T0+0      message A  -> chat is open, expect NO notification
#   T0+70s    back, home
#   T0+100s   app killed (pid verified gone), message B -> expect a notification
#   T0+305s   tap that notification -> expect the right chat
#   T0+330s   home again, then idle; messages C1/C2/C3 at T0+400/460/520 (cold-start test)
set -uo pipefail

PKG=com.abdullah.messenger
OUT=audit-out3
mkdir -p "$OUT"
T0=${AUDIT_T0:?set AUDIT_T0}
t0=$(date -u -d "$T0" +%s)
say() { echo "@@@ $*"; }
wait_until() { local t=$1; while [ "$(date +%s)" -lt "$t" ]; do sleep 2; done; echo "@@@ at $(date -u +%H:%M:%S) (target $(date -u -d @$t +%H:%M:%S))"; }
dump_notif() { timeout 25 adb shell dumpsys notification --noredact 2>/dev/null > "$OUT/$1"; }
snap() { timeout 25 adb exec-out screencap -p > "$OUT/$1" 2>/dev/null || true; }
dump_ui() { timeout 40 adb shell uiautomator dump /sdcard/dump.xml >/dev/null 2>&1 || true; timeout 15 adb pull /sdcard/dump.xml "$OUT/$1" >/dev/null 2>&1 || true; }
tap_text_if() {
  local xml=$1; shift
  local hit=0 w
  for w in "$@"; do grep -q "$w" "$xml" 2>/dev/null && hit=1; done
  if [ "$hit" != "1" ]; then echo "SKIP_TAP none of: $*"; return 1; fi
  local xy; xy=$(python3 ci/parse_tap.py "$xml" "$@" || echo "160 150")
  echo "TAP $xy"
  adb shell input tap $xy || true
  return 0
}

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

measure() { # measure <case> <marker> <expect> <secs>
  local case=$1 marker=$2 expect=$3 secs=$4 found=0 when lat detected start
  start=$(date +%s%3N)
  local end=$(( $(date +%s) + secs ))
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
  echo "CASE=$case EXPECT=$expect FOUND=$found POLL_START_MS=$start DETECTED_MS=$detected WHEN_MS=$when LATENCY_MS=$lat" >> "$OUT/results.txt"
  cp "$OUT/notif-$case-last.txt" "$OUT/notif-$case.txt" 2>/dev/null || true
  echo "RESULT $case found=$found"
}

adb wait-for-device
adb shell settings put global window_animation_scale 0 || true
adb shell settings put global transition_animation_scale 0 || true
adb shell settings put global animator_duration_scale 0 || true
adb shell input keyevent 82 || true
sleep 2
adb install -r app.apk || adb install app.apk || true
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true
adb shell appops set $PKG POST_NOTIFICATION allow || true
adb logcat -b events -v epoch > "$OUT/events.log" 2>&1 &
adb logcat -v epoch > "$OUT/logcat.log" 2>&1 &

adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 || true
sleep 15
login_once a || say "LOGIN_FAILED"

# wait for the chat list to be really there
LIST_OK=0
for i in $(seq 1 20); do
  dump_ui ui-wait.xml
  if grep -q "calltest2" "$OUT/ui-wait.xml" 2>/dev/null; then LIST_OK=1; say "LIST_OK after $i"; break; fi
  sleep 5
done
[ "$LIST_OK" = "1" ] || say "LIST_NEVER_APPEARED"
tap_text_if "$OUT/ui-wait.xml" "مش دلوقتي" "بعدين" "سماح" >/dev/null 2>&1 || true
sleep 2
dump_ui ui-list.xml
snap 1-list.png
say "READY now=$(date -u +%H:%M:%S) t0=$(date -u -d @$t0 +%H:%M:%S)"

# ===== A: chat open =====
wait_until $((t0 - 45))
dump_ui ui-a-list.xml
tap_text_if "$OUT/ui-a-list.xml" "calltest2" || tap_text_if "$OUT/ui-list.xml" "calltest2"
sleep 6
snap 2-chat-open.png
dump_ui ui-a-chat.xml
if grep -q "calltest2" "$OUT/ui-a-chat.xml" 2>/dev/null; then say "CHAT_OPEN_CONFIRMED"; else say "CHAT_OPEN_UNCERTAIN"; fi
wait_until $((t0 - 5))
measure fg_chat3 no 65
snap 2-after.png

# ===== B: killed app =====
wait_until $((t0 + 70))
adb shell input keyevent 4 || true
sleep 2
adb shell input keyevent 3 || true
sleep 4
adb shell am kill $PKG || true
sleep 2
for i in 1 2 3; do
  P=$(adb shell pidof $PKG 2>/dev/null | tr -d '\r')
  [ -z "$P" ] && break
  echo "still alive pid=$P, killing again"
  adb shell am kill $PKG || true
  sleep 3
done
adb shell pidof $PKG > "$OUT/pid-before-killed.txt" 2>&1 || true
echo "PID_FILE=[$(cat "$OUT/pid-before-killed.txt")]"
wait_until $((t0 + 100))
measure killed3 yes 195
dump_notif notif-killed3-after.txt

# ===== tap the notification =====
wait_until $((t0 + 305))
adb shell cmd statusbar expand-notifications || true
sleep 3
snap 3-shade.png
dump_ui ui-b-shade.xml
if tap_text_if "$OUT/ui-b-shade.xml" "M-killed3-$RUN_ID" "calltest2"; then
  sleep 12
  snap 4-opened.png
  dump_ui ui-b-opened.xml
  adb shell dumpsys activity activities | grep -i mResumedActivity > "$OUT/b-resumed.txt" 2>&1 || true
  # المحادثة مفتوحة = حقل الكتابة موجود؛ القايمة = حقل البحث. ده الفرق
# بين «فتح المحادثة الصح» و«فتح القايمة».
if grep -q "اكتب رسالة" "$OUT/ui-b-opened.xml" 2>/dev/null; then
  say "TAP_OPENED_CHAT"
elif grep -q "دوّر على محادثة" "$OUT/ui-b-opened.xml" 2>/dev/null; then
  say "TAP_OPENED_LIST_NOT_CHAT"
else
  say "TAP_OPENED_UNKNOWN"
fi
else
  say "TAP_NOT_FOUND"
fi

# ===== cold-start window: idle in background, C1/C2/C3 arrive =====
adb shell input keyevent 3 || true
wait_until $((t0 + 560))
adb shell dumpsys notification --noredact > "$OUT/dumpsys-final.txt" 2>&1 || true
adb shell dumpsys deviceidle > "$OUT/deviceidle-final.txt" 2>&1 || true
adb logcat -d > "$OUT/logcat-dump.txt" 2>&1 || true
say "DONE"
cat "$OUT/results.txt" 2>/dev/null || true
