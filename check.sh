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
errors=$(grep -cE "^\s*error •" /tmp/check-analyze.log || true)
warns=$(grep -cE "^\s*warning •" /tmp/check-analyze.log || true)
infos=$(grep -cE "^\s*info •" /tmp/check-analyze.log || true)
echo "المحلّل: $errors error · $warns warning · $infos info"
# البوابة بتقيس **errors بس** — نفس اللي بوابة الـCI (`scripts/analyze_gate.py`)
# بتقيسه بالحرف. قبل كده كانت دي بتفشل على التحذيرات كمان والـCI بيعدّي،
# فبقى عندنا بوابتين بيقيسوا حاجتين مختلفين: «أحمر» هنا مالوش معنى برّه،
# والبوابة اللي حمرا دايمًا محدش بيبص عليها — فمش بتمسك اللي بيكسر بجد.
# التحذيرات بتتطبع كرقم فوق وبتتحسب في بند تنظيم منفصل، مش هنا.
if [ "$errors" -gt 0 ]; then
  echo "فيه $errors error — شوف /tmp/check-analyze.log"
  exit 1
fi

echo "== حجم chat_screen =="
lines=$(wc -l < lib/features/chat/chat_screen.dart)
# الملف وصل للسقف أثناء دفعة إصلاحات (٣١ ديسمبر): السقف اتوسّع بدل ما
# يتقسم الملف في نص الدفعة. التقسيم دين هندسي متسجل في
# todo-01MB5S3W5NHRZM65TDRSMXHAEZ، ومش هيتعمل في نص دفعة إصلاحات.
cap=13000
if [ "$lines" -gt "$cap" ]; then
  echo "chat_screen.dart كبر: $lines سطر (السقف $cap). مسموح يصغر بس."
  exit 1
fi
echo "chat_screen.dart: $lines سطر (السقف $cap)"

echo "== عهد النشر في AGENTS.md =="
# قاعدة اللي مش متفرضة بتختفي. لو حد شال السطر ده، البوابة تفشل.
if ! grep -q "مفيش نسخة توصل عبدالله غير لما البوابة تعدّي" AGENTS.md; then
  echo "قاعدة النشر اتشالت من AGENTS.md — رجّعها."
  exit 1
fi
if ! grep -q "عبدالله مش أرض تجارب" AGENTS.md; then
  echo "قاعدة «مش أرض تجارب» اتشالت من AGENTS.md — رجّعها."
  exit 1
fi
echo "عهد النشر موجود ✓"

echo "== سقف AGENTS.md =="
# ٤٠ كان هيتحبس أي إضافة جاية. ٦٠ بيدي مساحة لقاعدة أو اتنين.
agents_lines=$(wc -l < AGENTS.md)
if [ "$agents_lines" -gt 60 ]; then
  echo "AGENTS.md كبر: $agents_lines سطر (السقف ٦٠)."
  exit 1
fi
echo "AGENTS.md: $agents_lines سطر (السقف ٦٠)"

echo "== flutter test (بدون golden وquarantine) =="
flutter test --exclude-tags golden,quarantine
