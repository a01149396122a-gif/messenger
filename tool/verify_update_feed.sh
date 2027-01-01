#!/usr/bin/env bash
# فحص إن الفيد بيوصّل النسخة المنشورة فعلاً، قبل ما النشر يتحسب «خلص».
#
# بيفشل لو أي حاجة من دول حصلت:
#   1. رقم البناء في نسخة الويب المنشورة (preview/version.json) مش مطابق
#      لرقم الفيد (صف app_config). ده بيسمّي «الويب على 291 والفيد على 292».
#   2. رابط التنزيل مش بيرجّع 200.
#   3. حجم الملف اللي على الرابط مش مطابق للحجم اللي في الفيد.
#   4. البصمة الفعلية للملف مش مطابقة للبصمة اللي في الفيد.
#   5. ملف update.json بقى أحدث من الصف — يعني حد كتب فيه ونسي الصف،
#      والتطبيق بياخد الأحدث بينهم فبيرجع لنسخة قديمة.
#
# الاستخدام:
#   tool/verify_update_feed.sh
#
# القراءة عامة: السكربت بينادي rpc('app_update_feed') بالـanon key اللي في
# lib/supabase_config.dart — نفس المسار اللي التطبيق بيقرا منه، ومن غير أي سر.
# لو SUPABASE_DB_URL متظبط بيقرا بالـpsql بدل الـrpc (مسار احتياطي).
#
# متغيّرات للاختبار:
#   VERSION_URL       ملف النسخة المنشورة (افتراضي: نسخة الويب على gh-pages)
#   VERSION_FILE      ملف محلي بدل الجلب من النت
#   UPDATE_FEED_URL   ملف الفيد الثابت على الموقع
#   FEED_RPC          اسم الدالة (افتراضي: app_update_feed)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION_URL="${VERSION_URL:-https://a01149396122a-gif.github.io/messenger-web/preview/version.json}"
VERSION_FILE="${VERSION_FILE:-}"
UPDATE_FEED_URL="${UPDATE_FEED_URL:-https://a01149396122a-gif.github.io/messenger-web/update.json}"
FEED_RPC="${FEED_RPC:-app_update_feed}"
CONFIG_DART="${CONFIG_DART:-lib/supabase_config.dart}"

FAIL=0
fail() { echo "FAIL: $*" >&2; FAIL=1; }
ok() { echo "OK:   $*"; }
warn() { echo "WARN: $*" >&2; }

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

# 2) صف الفيد — rpc بالـanon key، أو psql لو SUPABASE_DB_URL متظبط
FEED_SOURCE=""
ROW=""
if [ -n "${SUPABASE_DB_URL:-}" ]; then
  FEED_SOURCE="psql"
  ROW=$(psql "$SUPABASE_DB_URL" -X -q -t -A -F'|' \
    -c "select latest_build, download_url, download_size, download_sha256, min_supported_build from public.app_config where id = 1;")
else
  FEED_SOURCE="rpc:$FEED_RPC"
  if [ ! -f "$CONFIG_DART" ]; then
    echo "FAIL: مش لاقي $CONFIG_DART عشان أقرا منه عنوان المشروع والمفتاح العام" >&2
    exit 1
  fi
  SB_URL=$(grep -o "supabaseUrl = '[^']*'" "$CONFIG_DART" | sed "s/.*= '//;s/'$//" || true)
  SB_KEY=$(grep -o "supabaseAnonKey = '[^']*'" "$CONFIG_DART" | sed "s/.*= '//;s/'$//" || true)
  if [ -z "$SB_URL" ] || [ -z "$SB_KEY" ]; then
    echo "FAIL: مقدرتش أقرا supabaseUrl / supabaseAnonKey من $CONFIG_DART" >&2
    exit 1
  fi
  RESP=$(curl -sS --max-time 30 -w $'\n%{http_code}' \
    -X POST "$SB_URL/rest/v1/rpc/$FEED_RPC" \
    -H "apikey: $SB_KEY" -H "Authorization: Bearer $SB_KEY" \
    -H 'Content-Type: application/json' -d '{}' || true)
  CODE=$(printf '%s' "$RESP" | tail -1)
  BODY=$(printf '%s' "$RESP" | sed '$d')
  if [ "$CODE" != "200" ]; then
    echo "FAIL: الدالة $FEED_RPC مش بترد 200 (ردت: ${CODE:-مفيش})" >&2
    printf '%s\n' "$BODY" | head -3 >&2
    exit 1
  fi
  ROW=$(printf '%s' "$BODY" | python3 -c '
import json,sys
d=json.load(sys.stdin)
if isinstance(d,list):
    d=d[0] if d else None
if not isinstance(d,dict):
    sys.exit("الدالة رجعت شكل مش متوقع")
def g(k):
    v=d.get(k)
    return "" if v is None else str(v)
print("|".join([g("latest_build"),g("download_url"),g("download_size"),g("download_sha256"),g("min_supported_build")]))
' 2>/dev/null || true)
  if [ -z "$ROW" ]; then
    echo "FAIL: الدالة $FEED_RPC رجعت صف مش مقروء" >&2
    printf '%s\n' "$BODY" | head -3 >&2
    exit 1
  fi
fi

FB=$(printf '%s' "$ROW" | cut -d'|' -f1)
FURL=$(printf '%s' "$ROW" | cut -d'|' -f2)
FSIZE=$(printf '%s' "$ROW" | cut -d'|' -f3)
FSHA=$(printf '%s' "$ROW" | cut -d'|' -f4)
FMIN=$(printf '%s' "$ROW" | cut -d'|' -f5)

if [ -z "$FB" ] || [ -z "$FURL" ]; then
  echo "FAIL: صف الفيد مش مقروء أو فاضي (مصدر: $FEED_SOURCE)" >&2
  exit 1
fi
ok "الفيد ($FEED_SOURCE): بناء $FB، $FSIZE بايت، ${FSHA:0:12}…"
echo "      $FURL"

if [ "$FB" != "$DEPLOYED" ]; then
  fail "الويب على $DEPLOYED والفيد على $FB — النشر مش مكتمل"
fi
if [ -n "$FMIN" ] && [ "$FMIN" -gt "$FB" ]; then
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

# 5) ملف update.json مش أحدث من الصف
#    التطبيق بياخد الأحدث بين الصف والملف، فالملف لو سبق الصف بيرجّع الناس
#    لنسخة قديمة من غير ما حد ياخد باله.
UF_BODY=$(curl -sL --max-time 30 "$UPDATE_FEED_URL" || true)
if [ -z "$UF_BODY" ]; then
  warn "مقدرتش أقرا update.json ($UPDATE_FEED_URL) — مش هقدر أتأكد إنه مش أحدث من الصف"
else
  UF_B=$(printf '%s' "$UF_BODY" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("latest_build",""))' 2>/dev/null || true)
  if [ -z "$UF_B" ]; then
    warn "update.json ملوش latest_build — مش هقدر أقارن"
  elif [ "$UF_B" -gt "$FB" ]; then
    fail "update.json على $UF_B والفيد على $FB — الملف أحدث من الصف، يعني حد كتب فيه ونسي الصف، والتطبيق بياخد الأحدث فبيرجع لـ$UF_B"
  else
    ok "update.json مش أحدث من الصف ($UF_B ≤ $FB)"
  fi
fi

if [ "$FAIL" != "0" ]; then
  echo "النتيجة: فشل — النشر مش مكتمل" >&2
  exit 1
fi
echo "النتيجة: PASS — الفيد بيوصّل النسخة المنشورة"
