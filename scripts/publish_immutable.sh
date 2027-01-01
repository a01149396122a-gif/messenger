#!/usr/bin/env bash
# نسخة ثابتة لكل بيلد: preview/b<رقم>/ — تتكتب مرة واحدة وما تتغيّرش أبدًا.
# الهدف: أي وكيل يقدر يختبر بيلد بعينه ويقول «النتيجة على b279» وتبقى حقيقية،
# حتى لو preview/ اتبدّل ببيلد أحدث في النص.
set -euo pipefail
BUILD="${1:?usage: publish_immutable.sh <build-number>}"
SRC=/workspace/messenger/build/web
DST=/workspace/mweb/preview
DST_B="$DST/b$BUILD"
TOKEN_FILE=/home/sandbox/.vault/github-token-9ca119/password

[ -f "$SRC/main.dart.js" ] || { echo "FAIL: مفيش بناء في $SRC"; exit 1; }
BUILT=$(python3 -c "import json;print(json.load(open('$SRC/version.json'))['build_number'])")
[ "$BUILT" = "$BUILD" ] || { echo "FAIL: البناء رقم $BUILT مش $BUILD"; exit 1; }

# الحارس: النسخة الثابتة عمرها ما تتكتب مرتين.
if [ -e "$DST_B" ]; then
  echo "FAIL: $DST_B موجود بالفعل — النسخة الثابتة ممنوع تتغيّر. اختر رقم بيلد جديد."
  exit 1
fi

mkdir -p "$DST_B"
cp -a "$SRC/." "$DST_B/"
cp "$DST/index.html" "$DST_B/index.html"
cp "$DST/sw.js" "$DST_B/sw.js"
rm -f "$DST_B/flutter_service_worker.js"

# النسخة الثابتة لازم تكون كاملة: نقص ملف = نسخة مكسورة للأبد.
SRC_COUNT=$(find "$SRC" -type f | wc -l)
DST_COUNT=$(find "$DST_B" -type f | wc -l)
[ "$DST_COUNT" -ge "$SRC_COUNT" ] || { echo "FAIL: النسخة الثابتة $DST_COUNT ملف من $SRC_COUNT — نسخ ناقص"; rm -rf "$DST_B"; exit 1; }
for f in version.json index.html main.dart.js assets/FontManifest.json assets/AssetManifest.bin; do
  [ -s "$DST_B/$f" ] || { echo "FAIL: $f ناقص في النسخة الثابتة"; rm -rf "$DST_B"; exit 1; }
done

# base href + بصمات النسخة الثابتة بتشاور على نفسها، مش على الأحدث.
#
# البصمة اللي جاية من البناء بقت sha256 الباندل (شوف tool/deploy_web.sh)،
# مش رقم بناء — فالتعبيرات هنا بتقبل الاتنين. النسخة الثابتة بتفضل
# متبصمة برقم البيلد بتاعها هي: عنوانها هو اللي بيثبّتها، مش محتوى الملف.
python3 - "$DST_B" "$BUILD" <<'PY'
import re, sys, pathlib
d, build = pathlib.Path(sys.argv[1]), sys.argv[2]
idx = d / 'index.html'
s = idx.read_text(encoding='utf-8')
s = re.sub(r'<base href="[^"]*">', '<base href="/messenger-web/preview/b%s/">' % build, s, count=1)
s = re.sub(r'\?v=[A-Za-z0-9._-]+', '?v=%s' % build, s)
idx.write_text(s, encoding='utf-8')
sw = d / 'sw.js'
t = sw.read_text(encoding='utf-8')
t = re.sub(r"STAMPED_BUILD = '[A-Za-z0-9._-]+'", "STAMPED_BUILD = '%s'" % build, t)
sw.write_text(t, encoding='utf-8')
b = d / 'flutter_bootstrap.js'
u = b.read_text(encoding='utf-8')
u = re.sub(r'main\.dart\.js\?v=[A-Za-z0-9._-]+', 'main.dart.js?v=%s' % build, u)
if 'main.dart.js?v=' not in u:
    u = u.replace('main.dart.js', 'main.dart.js?v=%s' % build)
b.write_text(u, encoding='utf-8')
print('b%s: base href + stamps' % build)
PY

cd /workspace/mweb
git add -A
git -c user.email=agent@instinct -c user.name=instinct commit -q -m "preview: ثابت b$BUILD"
TOKEN=$(cat "$TOKEN_FILE")
git push -q "https://x-access-token:${TOKEN}@github.com/a01149396122a-gif/messenger-web.git" HEAD:gh-pages
echo "IMMUTABLE PUBLISHED b$BUILD"
