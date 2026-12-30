#!/usr/bin/env bash
# بوابة ما قبل الدفع. لازم تعدّي قبل أي commit يتدفع.
#
# الـgoldens والـquarantine مستبعدين عن قصد: الأولى بتقارن بكسلات على بيئة
# مش بيئتنا، والتانية تستات معروفة بالفشل بسبب مشترك لسه متصلحش. «أخضر»
# هنا معناها: المحلّل نضيف، والسلوك اللي بنتحكم فيه شغال.
set -euo pipefail
cd "$(dirname "$0")"

echo "== flutter analyze =="
flutter analyze --no-pub 2>&1 | tee /tmp/check-analyze.log
if grep -qE "^\s*(error|warning) •" /tmp/check-analyze.log; then
  echo "فيه errors/warnings فوق — شوف /tmp/check-analyze.log"
  exit 1
fi

echo "== حجم chat_screen =="
lines=$(wc -l < lib/features/chat/chat_screen.dart)
cap=12632   # 13428 -> 12632 بعد تفكيك مسار الإرسال (وكيل C) — مسموح يصغر بس
if [ "$lines" -gt "$cap" ]; then
  echo "chat_screen.dart كبر: $lines سطر (السقف $cap). مسموح يصغر بس."
  exit 1
fi
echo "chat_screen.dart: $lines سطر (السقف $cap)"

echo "== flutter test (بدون golden وquarantine) =="
flutter test --exclude-tags golden,quarantine
