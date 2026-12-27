#!/usr/bin/env bash
# فحص إن الفيد بيوصّل النسخة المنشورة فعلاً، قبل ما النشر يتحسب «خلص».
#
# بيفشل لو أي حاجة من دول حصلت:
#   1. رقم البناء في نسخة الويب المنشورة (preview/version.json) مش مطابق
#      لرقم الفيد (صف app_config). ده بيسمّي «الويب على 291 والفيد على 292».
#   2. رابط التنزيل مش بيرجّع 200.
#   3. حجم الملف اللي على الرابط مش مطابق للحجم اللي في الفيد.
#   4. البصمة الفعلية للملف مش مطابقة للبصمة اللي في الفيد.
#
# الاستخدام:
#   SUPABASE_DB_URL='postgresql://...' tool/verify_update_feed.sh
#
# متغيّرات للاختبار:
#   VERSION_URL   ملف النسخة المنشورة (افتراضي: نسخة الويب على gh-pages)
#   VERSION_FILE  ملف محلي بدل الجلب من النت
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION_URL="${VERSION_URL:-https://a01149396122a-gif.github.io/messenger-web/preview/version.json}"
VERSION_FILE="${VERSION_FILE:-}"

FAIL=0
fail() { echo "FAIL: $*" >&2; FAIL=1; }
ok() { echo "OK:   $*"; }

# 1) النسخة المنشورة على الويب
if [ -n "$VERSION_FILE" ]; then
  BODY=$(cat "$VERSION_FILE")
else
  BODY=$(curl -sL --max-time 30 "$VERSION_URL" || true)
fi
if [ -z "$BODY" ]; then
  echo "FAIL: مقدرتش أقرا ملف النسخة ($VERSION_URL)" >&2
  exit 1
fi
DEPLOYED=$(printf '%s' "$BODY" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("build_number",""))' 2>/dev/null || true)
if [ -z "$DEPLOYED" ]; then
  echo "FAIL: ملف النسخة ملوش build_number" >&2
  exit 1
fi
ok "المنشور على الويب: $DEPLOYED"

# 2) صف الفيد
if [ -z "${SUPABASE_DB_URL:-}" ]; then
  echo "FAIL: SUPABASE_DB_URL مش متظبط — مفيش طريقة أقرا الفيد" >&2
  exit 1
fi
ROW=$(psql "$SUPABASE_DB_URL" -X -q -t -A -F'|' \
  -c "select latest_build, download_url, download_size, download_sha256, min_supported_build from public.app_config where id = 1;")
FB=$(printf '%s' "$ROW" | cut -d'|' -f1)
FURL=$(printf '%s' "$ROW" | cut -d'|' -f2)
FSIZE=$(printf '%s' "$ROW" | cut -d'|' -f3)
FSHA=$(printf '%s' "$ROW" | cut -d'|' -f4)
FMIN=$(printf '%s' "$ROW" | cut -d'|' -f5)

if [ -z "$FB" ] || [ -z "$FURL" ]; then
  echo "FAIL: صف الفيد مش مقروء أو فاضي" >&2
  exit 1
fi
ok "الفيد: بناء $FB، $FSIZE بايت، ${FSHA:0:12}…"
echo "      $FURL"

if [ "$FB" != "$DEPLOYED" ]; then
  fail "الويب على $DEPLOYED والفيد على $FB — النشر مش مكتمل"
fi
if [ "$FMIN" -gt "$FB" ]; then
  fail "min_supported_build ($FMIN) أكبر من رقم الفيد ($FB)"
fi

# 3) الرابط حي وحجمه مطابق
HEAD=$(curl -sIL --max-time 60 "$FURL" | tr -d '\r' || true)
CODE=$(printf '%s\n' "$HEAD" | awk '/^HTTP\//{c=$2} END{print c}')
LEN=$(printf '%s\n' "$HEAD" | awk 'tolower($1)=="content-length:"{l=$2} END{print l}')
if [ "$CODE" != "200" ]; then
  fail "الرابط مش بيرجّع 200 (رجّع: ${CODE:-مفيش})"
else
  ok "الرابط: 200"
fi
if [ -n "$LEN" ] && [ "$LEN" != "$FSIZE" ]; then
  fail "حجم الرابط ($LEN) مش مطابق لحجم الفيد ($FSIZE)"
elif [ -n "$LEN" ]; then
  ok "الحجم مطابق: $LEN بايت"
fi

# 4) البصمة الفعلية للملف
if [ "$CODE" = "200" ]; then
  ACTUAL=$(curl -sL --max-time 300 "$FURL" | sha256sum | cut -d' ' -f1)
  if [ "$ACTUAL" != "$FSHA" ]; then
    fail "البصمة مش مطابقة: الملف ${ACTUAL:0:16}… والفيد ${FSHA:0:16}…"
  else
    ok "البصمة مطابقة: ${ACTUAL:0:16}…"
  fi
fi

if [ "$FAIL" != "0" ]; then
  echo "النتيجة: فشل — النشر مش مكتمل" >&2
  exit 1
fi
echo "النتيجة: PASS — الفيد بيوصّل النسخة المنشورة"
