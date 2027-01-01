#!/usr/bin/env bash
# اختبار بوابة النشر نفسها.
#
# البوابة اللي مااتجرّبتش على بناء ناقص مش بوابة. السكربت ده بيجرّبها على:
#   ١) الشجرة الكاملة            → لازم تعدّي
#   ٢) شجرة بلا شغل المكالمات    → لازم تفشل وتقول الرموز الناقصة
#   ٣) باندل ناقص سلسلة عربية    → لازم تفشل وتقول السلسلة
#   ٤) نفس الحالة باستثناء مكتوب → لازم تعدّي
#   ٥) استثناء من غير سبب        → البوابة ترفض الملف (exit 2)
#
# الاستخدام:  bash scripts/release_gate_selftest.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2

GATE=scripts/release_gate.py
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
npass=0
nfail=0

ok() { printf 'OK   %s\n' "$*"; npass=$((npass + 1)); }
bad() { printf 'FAIL %s\n' "$*"; nfail=$((nfail + 1)); }

# ------------------------------------------------------------------ ١) الكاملة
if python3 "$GATE" --skip-strings >"$work/full.log" 2>&1; then
  ok "الشجرة الكاملة عدّت فحص الرموز"
else
  bad "الشجرة الكاملة فشلت فحص الرموز — المفروض تعدّي"
  sed 's/^/     /' "$work/full.log"
fi

# ------------------------------------------- ٢) شجرة ناقصة: شغل المكالمات اتشال
# بنشيل مجلد المكالمات بالكامل — ده اللي بيحصل لما باتش المكالمات يرجع لورا:
# callDurationFor و endStatusForSide و blockedCallText و _armRingTimer يختفوا.
mkdir -p "$work/tree"
cp -a lib supabase pubspec.yaml "$work/tree"/
rm -rf "$work/tree/lib/features/calls"
if python3 "$GATE" --skip-strings --source-root "$work/tree" >"$work/missing.log" 2>&1; then
  bad "البوابة عدّت شجرة ناقصة (بلا شغل المكالمات) — المفروض تفشل"
  sed 's/^/     /' "$work/missing.log"
else
  if grep -q 'callDurationFor' "$work/missing.log" \
     && grep -q 'endStatusForSide' "$work/missing.log" \
     && grep -q '_armRingTimer' "$work/missing.log"; then
    ok "الشجرة الناقصة فشلت، والرموز الناقصة مذكورة بالاسم"
  else
    bad "الشجرة الناقصة فشلت بس التقرير مش بيسمّي رموز المكالمات"
    sed 's/^/     /' "$work/missing.log"
  fi
  # الرموز اللي بره مجلد المكالمات لازم تفضل سليمة (مفيش فشل كاذب)
  if grep -q 'p_heir' "$work/missing.log"; then
    bad "التقرير بيدّعي إن p_heir ناقص وهو موجود — فشل كاذب"
  else
    ok "الملكية (p_heir) مااتهمتش غلط"
  fi
fi

# ------------------------------------------------- ٣) باندل ناقص سلسلة عربية
# الباندلين مكتوبين بالترميز اللي dart2js بيطلعه (\uXXXX) زي اللايف بالظبط.
printf '%s\n' \
  'var a="\u0645\u0631\u062d\u0628\u0627 \u0628\u0643";' \
  'var b="\u062a\u0645 \u0627\u0644\u062d\u0630\u0641 \u0644\u0644\u062c\u0645\u064a\u0639";' \
  >"$work/prev.js"
printf '%s\n' \
  'var a="\u0645\u0631\u062d\u0628\u0627 \u0628\u0643";' \
  >"$work/new.js"

if python3 "$GATE" --previous-bundle "$work/prev.js" --new-bundle "$work/new.js" \
     >"$work/strings.log" 2>&1; then
  bad "البوابة عدّت باندل ناقص سلسلة — المفروض تفشل"
  sed 's/^/     /' "$work/strings.log"
else
  if grep -q 'تم الحذف للجميع' "$work/strings.log"; then
    ok "الباندل الناقص فشل، والسلسلة الناقصة مطبوعة"
  else
    bad "فشل بس التقرير مش بيقول السلسلة الناقصة"
    sed 's/^/     /' "$work/strings.log"
  fi
fi

# -------------------------------------- ٤) نفس الحالة باستثناء مكتوب فيه السبب
printf '%s\n' 'تم الحذف للجميع | الشاشة اتشالت بقرار من عبدالله في بناء ٢٥٠' \
  >"$work/exceptions.txt"
if python3 "$GATE" --previous-bundle "$work/prev.js" --new-bundle "$work/new.js" \
     --exceptions "$work/exceptions.txt" >"$work/excused.log" 2>&1; then
  ok "الاستثناء المكتوب فيه السبب عدّى البوابة"
else
  bad "الاستثناء المكتوب مااشتغلش"
  sed 's/^/     /' "$work/excused.log"
fi

# -------------------------------------------- ٥) استثناء من غير سبب مرفوض
printf '%s\n' 'تم الحذف للجميع' >"$work/bad-exceptions.txt"
python3 "$GATE" --previous-bundle "$work/prev.js" --new-bundle "$work/new.js" \
  --exceptions "$work/bad-exceptions.txt" >"$work/badexc.log" 2>&1
code=$?
if [ "$code" = 2 ]; then
  ok "استثناء من غير سبب اترفض (exit 2)"
else
  bad "استثناء من غير سبب عدّى أو رجع كود غلط (exit $code)"
  sed 's/^/     /' "$work/badexc.log"
fi

printf '\n%s صح · %s غلط\n' "$npass" "$nfail"
[ "$nfail" = 0 ] || exit 1
