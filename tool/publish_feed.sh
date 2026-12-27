#!/usr/bin/env bash
# نشر رقم النسخة في فيد التحديث (صف app_config في Supabase).
#
# ليه السكربت ده موجود: الفيد اتوقف عند 208 لأن كتابته كانت خطوة يدوية على
# مسار نشر اتغيّر. هنا الحجم والبصمة بيتقروا من ملف الـAPK نفسه، فمستحيل
# يتنشر رقم أو بصمة مش بتاعة الملف اللي اتبني.
#
# الاستخدام:
#   SUPABASE_DB_URL='postgresql://...' tool/publish_feed.sh path/to/app-release.apk \
#     --notes 'اللي اتغير في النسخة'
#
# خيارات:
#   --build N     رقم البناء (افتراضي: من pubspec.yaml)
#   --version V   رقم النسخة (افتراضي: من pubspec.yaml)
#   --url U       رابط التنزيل (افتراضي: ريلز messenger-releases بالاسم المتعارف عليه)
#   --notes T     ملاحظات الإصدار اللي بتظهر للمستخدم
#   --dry-run     يطبع اللي هيتنفذ من غير ما يكتب في القاعدة
#
# السكربت بيفشل (exit 1) لو: الملف مش موجود، الحجم مش منطقي، الرقم في اسم
# الملف مش مطابق لـpubspec، الرابط مش بيرجّع 200، أو حجم الرابط مش مطابق
# للملف. وفشل كمان لو القاعدة بعد الكتابة مش مطابقة للي اتبعت.
set -euo pipefail
cd "$(dirname "$0")/.."

APK=""
BUILD=""
BUILD_FLAG=0
VERSION=""
DL_URL=""
NOTES=""
DRY=0

while [ $# -gt 0 ]; do
  case "$1" in
    --build) BUILD="${2:-}"; BUILD_FLAG=1; shift 2 ;;
    --version) VERSION="${2:-}"; shift 2 ;;
    --url) DL_URL="${2:-}"; shift 2 ;;
    --notes) NOTES="${2:-}"; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
    -*) echo "خيار مش معروف: $1" >&2; exit 2 ;;
    *) APK="$1"; shift ;;
  esac
done

[ -n "$APK" ] || { echo "محتاج مسار الـAPK" >&2; exit 2; }
[ -f "$APK" ] || { echo "الملف مش موجود: $APK" >&2; exit 1; }

SIZE=$(stat -c%s "$APK" 2>/dev/null || stat -f%z "$APK")
if [ "$SIZE" -lt 5000000 ] || [ "$SIZE" -gt 200000000 ]; then
  echo "حجم مش منطقي للـAPK: $SIZE بايت" >&2
  exit 1
fi

SHA=$(sha256sum "$APK" | cut -d' ' -f1)
if [ "${#SHA}" -ne 64 ]; then
  echo "مقدرتش أحسب sha256 صح: $SHA" >&2
  exit 1
fi

PUBSPEC_VERSION=$(sed -n 's/^version: *//p' pubspec.yaml | head -1)
PS_VER="${PUBSPEC_VERSION%%+*}"
PS_BUILD="${PUBSPEC_VERSION##*+}"

NAME=$(basename "$APK")
FILE_BUILD=""
if [[ "$NAME" =~ \.([0-9]{2,4})- ]]; then
  FILE_BUILD="${BASH_REMATCH[1]}"
fi

[ -n "$BUILD" ] || BUILD="$PS_BUILD"
[ -n "$VERSION" ] || VERSION="$PS_VER"

case "$BUILD" in ''|*[!0-9]*) echo "رقم البناء مش رقم: '$BUILD'" >&2; exit 1 ;; esac
[ -n "$VERSION" ] || { echo "رقم النسخة فاضي" >&2; exit 1; }

if [ -n "$FILE_BUILD" ] && [ "$FILE_BUILD" != "$BUILD" ]; then
  echo "اسم الملف بيقول بناء $FILE_BUILD والرقم اللي هينشر $BUILD — مش هننشر تناقض" >&2
  exit 1
fi
if [ "$BUILD_FLAG" != "1" ] && [ -n "$PS_BUILD" ] && [ "$PS_BUILD" != "$BUILD" ]; then
  echo "pubspec بيقول $PS_BUILD والرقم اللي هينشر $BUILD — راجع قبل ما تنشر" >&2
  exit 1
fi
if [ "$BUILD_FLAG" = "1" ] && [ -n "$PS_BUILD" ] && [ "$PS_BUILD" != "$BUILD" ]; then
  echo "تحذير: pubspec في الشجرة دي بيقول $PS_BUILD، والرقم اللي هينشر $BUILD (ماشي بالرقم اللي انت حددته)" >&2
fi

if [ -z "$DL_URL" ]; then
  DL_URL="https://github.com/a01149396122a-gif/messenger-releases/releases/download/v${VERSION}.${BUILD}/messenger-${VERSION}.${BUILD}-arm64-v8a.apk"
fi

echo "بناء:   $BUILD"
echo "نسخة:   $VERSION+$BUILD"
echo "حجم:    $SIZE بايت"
echo "بصمة:   $SHA"
echo "رابط:   $DL_URL"

# الرابط لازم يكون حي وحجمه مطابق للملف قبل أي كتابة.
HEAD=$(curl -sIL --max-time 60 "$DL_URL" | tr -d '\r' || true)
CODE=$(printf '%s\n' "$HEAD" | awk '/^HTTP\//{c=$2} END{print c}')
LEN=$(printf '%s\n' "$HEAD" | awk 'tolower($1)=="content-length:"{l=$2} END{print l}')
if [ "$CODE" != "200" ]; then
  echo "الرابط مش بيرجّع 200 (رجّع: ${CODE:-مفيش}) — مش هننشر رابط ميت" >&2
  exit 1
fi
if [ "$LEN" != "$SIZE" ]; then
  echo "حجم الرابط ($LEN) مش مطابق للملف ($SIZE) — مش هننشر" >&2
  exit 1
fi
echo "الرابط مطابق: 200 و$LEN بايت"

SQL="select public.publish_app_update((:'build')::int, :'ver', :'url', :'sha', (:'size')::bigint, nullif(:'notes',''));"

if [ "$DRY" = "1" ]; then
  echo "--- dry-run، مش هيتكتب حاجة ---"
  echo "$SQL"
  exit 0
fi

if [ -z "${SUPABASE_DB_URL:-}" ]; then
  echo "SUPABASE_DB_URL مش متظبط — مفيش قاعدة تتكتب فيها" >&2
  exit 1
fi

psql "$SUPABASE_DB_URL" -X -q -v ON_ERROR_STOP=1 \
  -v build="$BUILD" -v ver="$VERSION+$BUILD" -v url="$DL_URL" \
  -v sha="$SHA" -v size="$SIZE" -v notes="$NOTES" \
  -c "$SQL" >/dev/null

ROW=$(psql "$SUPABASE_DB_URL" -X -q -t -A -F'|' \
  -c "select latest_build, download_size, download_sha256 from public.app_config where id = 1;")

RB=$(printf '%s' "$ROW" | cut -d'|' -f1)
RS=$(printf '%s' "$ROW" | cut -d'|' -f2)
RH=$(printf '%s' "$ROW" | cut -d'|' -f3)

if [ "$RB" != "$BUILD" ] || [ "$RS" != "$SIZE" ] || [ "$RH" != "$SHA" ]; then
  echo "القاعدة بعد الكتابة مش مطابقة: build=$RB size=$RS sha=$RH" >&2
  exit 1
fi

echo "اتنشر: الفيد بقى $RB و$RS بايت و${RH:0:12}…"
