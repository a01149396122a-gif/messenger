#!/usr/bin/env bash
# بياخد نسخة «سكيما فقط» من القاعدة الحقيقية، تتستخدم كـfixture في CI.
#
# ليه: إعادة بناء السكيما من 000a + ١٣٧ ملف باتش مش بتعدّي (٥ ملفات بتفشل
# على تطبيق من الصفر — التفاصيل في supabase/tests/fixtures/README.md).
# الـfixture بيمثّل السكيما اللي شغالة فعلًا، فتستات RLS بتختبر الحقيقة.
#
# الاستخدام:
#   SUPABASE_DB_URL='postgres://...' ./scripts/dump_schema_fixture.sh
#
# الملف الناتج: supabase/tests/fixtures/schema.sql (بدون بيانات).
# رجّعه تاني بعد أي باتش بيمس SQL.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -z "${SUPABASE_DB_URL:-}" ]; then
  echo "محتاج SUPABASE_DB_URL (Supabase → Settings → Database → Connection string)." >&2
  exit 2
fi

out=supabase/tests/fixtures/schema.sql
mkdir -p "$(dirname "$out")"

# مفيش --no-privileges: الـGRANTs جزء من سلوك RLS. من غيرها المستخدم
# authenticated مالوش USAGE على schema public، والتست بيفشل بـ42501.
#
# schema-only: مفيش بيانات مستخدمين في الملف. public فيه الجداول والسياسات
# والدوال، وauth فيه users اللي المفاتيح الأجنبية بتشاور عليه، وprivate
# فيه جداول داخلية الدوال بتقرا منها.
# --clean --if-exists: الـfixture بيبدأ بمسح المخططات، عشان يترجع على قاعدة
# فيها public أصلًا (زي قاعدة CI الجديدة) من غير «schema public already exists».
pg_dump "$SUPABASE_DB_URL" \
  --schema-only --clean --if-exists --no-owner --no-comments \
  --schema=public --schema=auth --schema=private \
  -f "$out"

# تنظيف اللي بيتغيّر كل مرة ومالوش لازمة في fixture
sed -i -E '/^-- Dumped (from|by|on)/d; /^SET (transaction_timeout|idle_in_transaction_session_timeout)/d' "$out"

size=$(stat -c%s "$out" 2>/dev/null || stat -f%z "$out")
if [ "$size" -lt 5000 ]; then
  echo "الملف طلع صغير ($size بايت) — غالبًا الرابط غلط أو الصلاحية مقطوعة." >&2
  exit 1
fi

# الريبو عام: الملف ده بيتحفظ في git. --schema-only بيمنع البيانات، والحارس
# ده بيمنع أي حاجة تتسرّب بالغلط (صفوف، روابط اتصال، توكنات).
leak=0
if grep -qE '^COPY .* FROM stdin' "$out"; then
  echo "خطر: فيه بلوك بيانات (COPY ... FROM stdin) جوّه الـfixture." >&2; leak=1
fi
if grep -qE '^INSERT INTO ' "$out"; then
  echo "خطر: فيه INSERT جوّه الـfixture." >&2; leak=1
fi
if grep -qE 'postgres(ql)?://|eyJ[A-Za-z0-9_-]{10,}' "$out"; then
  echo "خطر: فيه رابط اتصال أو توكن JWT جوّه الـfixture." >&2; leak=1
fi
if [ "$leak" = "1" ]; then
  echo "الملف ماتحفظش. شيل اللي فوق وأعد التوليد." >&2
  rm -f "$out"
  exit 1
fi

echo "تم: $out ($size بايت) — سكيما بس، مفيش بيانات ولا أسرار"
