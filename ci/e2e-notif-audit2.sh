#!/usr/bin/env bash
# Second pass: only the two cases the first run could not measure cleanly —
# foreground-with-chat-open, and a truly killed app (process verified gone).
set -uo pipefail

PKG=com.abdullah.messenger
OUT=audit-out2
mkdir -p "$OUT"
CHAT_1TO1=a4bca8ff-8e5b-4dfc-a016-e95684b6c329
SHA=${GITHUB_SHA:-$(git rev-parse HEAD)}

say() { echo "@@@ $*"; }
signal() { if ! gh api -X POST "repos/$REPO/git/refs" -f ref="refs/heads/$1" -f sha="$SHA" >/dev/null 2>&1; then echo "SIGNAL_FAILED $1"; fi; }
wait_ref() {
  local n=$1 end=$((SECONDS + $2))
  while [ $SECONDS -lt $end ]; do
    if gh api "repos/$REPO/git/ref/heads/$n" >/dev/null 2>&1; then echo "GOT $n"; return 0; fi
    sleep 2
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

case_send() {
  local name=$1 expect=$2 secs=${3:-150}
  say "WANT $name"
  signal "want-$name-$RUN_ID"
  if wait_ref "go-$name-$RUN_ID" 300; then
    measure "$name" "M-$name-$RUN_ID" "$expect" "$secs"
  else
    echo "CASE=$name SKIPPED_NO_GO" >> "$OUT/results.txt"
  fi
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

# ===== case A: foreground, the chat itself open =====
tap_text_if "$OUT/ui-after-login.xml" "calltest2"
sleep 6
snap a-chat-open.png
dump_ui ui-a.xml
if grep -q "calltest2" "$OUT/ui-a.xml" 2>/dev/null; then say "CHAT_OPEN_CONFIRMED"; else say "CHAT_OPEN_UNCERTAIN"; fi
case_send fg_chat2 no 90
snap a-after.png
adb shell input keyevent 4 || true
sleep 2
adb shell input keyevent 3 || true
sleep 4

# ===== case B: app killed for real, process verified gone =====
adb shell am kill $PKG || true
sleep 2
for i in 1 2 3; do
  P=$(adb shell pidof $PKG 2>/dev/null | tr -d '\r')
  if [ -z "$P" ]; then break; fi
  echo "still alive pid=$P, killing again"
  adb shell am kill $PKG || true
  sleep 3
done
adb shell pidof $PKG > "$OUT/pid-before-killed.txt" 2>&1 || true
echo "PID_FILE=[$(cat "$OUT/pid-before-killed.txt")]"
dump_ui ui-before-killed.xml
case_send killed2 yes 180
dump_notif notif-killed2-after.txt
adb shell cmd statusbar expand-notifications || true
sleep 3
snap b-shade.png
dump_ui ui-b-shade.xml
# المعاينة مقفولة (وده الصح للخصوصية)، فجسم الإشعار «رسالة جديدة» ومش
# فيه الماركر. بندوس على كارت الإشعار نفسه من العنوان/الجسم الظاهر.
tap_text_if "$OUT/ui-b-shade.xml" "رسالة جديدة" "Statustest" "M-killed2-$RUN_ID" "calltest2"
sleep 12
snap b-opened.png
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
adb shell dumpsys notification --noredact > "$OUT/dumpsys-final.txt" 2>&1 || true
adb logcat -d > "$OUT/logcat-dump.txt" 2>&1 || true
signal "done-$RUN_ID"
cat "$OUT/results.txt" 2>/dev/null || true
