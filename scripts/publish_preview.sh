#!/usr/bin/env bash
# نشر البريفيو: نسخ build/web إلى preview/ مع حراسة الـservice worker.
#
# ليه سكربت: التسجيل المزدوج للـSW (sw.js بتاعنا + flutter_service_worker.js
# بتاع Flutter) هو اللي كان بيخلي المتصفح يخدم باندل قديم/مخلوط. الحارس هنا
# بيمنع النشر لو الملف الفاضي رجع، والسكربت بيضمن إن الـindex.html اللي
# بيتنشر بيسجّل sw.js مرة واحدة بس.
set -euo pipefail

BUILD="${1:?usage: publish_preview.sh <build-number>}"
SRC=/workspace/messenger/build/web
DST=/workspace/mweb/preview
KEEP=/tmp/preview-keep
TOKEN_FILE=/home/sandbox/.vault/github-token-9ca119/password

[ -f "$SRC/main.dart.js" ] || { echo "FAIL: مفيش بناء في $SRC"; exit 1; }
BUILT=$(python3 -c "import json;print(json.load(open('$SRC/version.json'))['build_number'])")
[ "$BUILT" = "$BUILD" ] || { echo "FAIL: البناء رقم $BUILT مش $BUILD"; exit 1; }

# الملفات اليدوية اللي بتتنشر زي ما هي (مش من بناء Flutter).
mkdir -p "$KEEP"
cp "$DST/index.html" "$KEEP/index.html"
cp "$DST/sw.js" "$KEEP/sw.js"

if [ -e "$DST/b$BUILD" ]; then echo "FAIL: النسخة الثابتة preview/b$BUILD موجودة بالفعل — ممنوع تتغيّر"; exit 1; fi
# النسخ المثبتة (preview/b<رقم>/) عمرها ما تتمسح بنشر جديد: بنشيلها جانبًا
# قبل تفريغ المجلد وبنرجّعها بعده. من غير ده كل نشر بيهدم الغرض منها.
# مساحة حرة قبل أي نسخ: امتلاء القرص بيعمل نسخ ناقص في سكوت (حصل فعلًا
# مع b282: ٣٧ ميجا بدل ٤٨ ومن غير version.json/main.dart.js).
AVAIL_MB=$(df -Pm /workspace | awk 'NR==2{print $4}')
[ "${AVAIL_MB:-0}" -ge 400 ] || { echo "FAIL: مساحة حرة ${AVAIL_MB}MB بس — محتاج ٤٠٠ ميجا على الأقل قبل النسخ"; exit 1; }
echo "disk: ${AVAIL_MB}MB متاح"
KEEP_B=$(mktemp -d)
for d in "$DST"/b*/; do [ -d "$d" ] && cp -a "$d" "$KEEP_B"/; done
rm -rf "$DST"; mkdir -p "$DST"
cp -a "$SRC/." "$DST/"
cp "$KEEP/index.html" "$DST/index.html"
cp "$KEEP/sw.js" "$DST/sw.js"
if [ -n "$(ls -A "$KEEP_B" 2>/dev/null)" ]; then
  cp -a "$KEEP_B"/. "$DST"/
  echo "immutable: رجّعت $(ls -A "$KEEP_B" | wc -l) نسخة مثبتة"
  # كل نسخة مثبتة لازم تكون كاملة، وإلا النشر بيدفع نسخة مكسورة.
  for d in "$DST"/b*/; do
    [ -d "$d" ] || continue
    for f in version.json index.html main.dart.js assets/FontManifest.json; do
      [ -s "$d$f" ] || { echo "FAIL: $(basename "$d") ناقصة ($f) — النشر مرفوض"; exit 1; }
    done
  done
  echo "immutable: كل النسخ المثبتة كاملة"
fi

# ٠) حارس اكتمال البناء: بناء اتقطع في نصه بيكتب version.json وmain.dart.js
#    وبيسيب assets/ ناقصة، فالتطبيق بيطلع بأيقونات مربعات. بنفشل النشر.
[ -f "$SRC/assets/FontManifest.json" ] || { echo "FAIL: assets/FontManifest.json مش موجود (بناء ناقص)"; exit 1; }
[ -s "$SRC/assets/FontManifest.json" ] || { echo "FAIL: FontManifest.json فاضي (بناء ناقص)"; exit 1; }
[ -f "$SRC/assets/AssetManifest.bin" ] || { echo "FAIL: AssetManifest.bin مش موجود (بناء ناقص)"; exit 1; }
[ -f "$SRC/assets/fonts/MaterialIcons-Regular.otf" ] || { echo "FAIL: خط الأيقونات مش موجود (بناء ناقص)"; exit 1; }
ASSET_COUNT=$(find "$SRC/assets" -type f | wc -l)
[ "$ASSET_COUNT" -ge 20 ] || { echo "FAIL: أصول البناء $ASSET_COUNT ملف بس (بناء ناقص)"; exit 1; }
echo "assets: $ASSET_COUNT ملف، الأصول كاملة"

# ١) خدمة Flutter الفاضية مالهاش لازمة: تسجيلها هو اللي بيعمل timeout ٤ ثواني
#    وبيسيب SW قديم شغال. بنمسحها، والحارس تحت بيفشل النشر لو رجعت.
rm -f "$DST/flutter_service_worker.js"
if [ -e "$DST/flutter_service_worker.js" ]; then
  echo "FAIL: flutter_service_worker.js لسه موجود"; exit 1
fi

# ٢) تسجيل sw.js لازم يكون مشروط (مش تسجيل تاني على نفس الـscope).
python3 - "$DST/index.html" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
old = """        navigator.serviceWorker.register('sw.js').catch(function () {});"""
new = """        navigator.serviceWorker.getRegistrations().then(function (regs) {
          var scope = new URL('./', location.href).href;
          for (var i = 0; i < regs.length; i++) {
            if (regs[i].scope === scope) return; // مسجّل بالفعل
          }
          navigator.serviceWorker.register('sw.js').catch(function () {});
        }).catch(function () {
          navigator.serviceWorker.register('sw.js').catch(function () {});
        });"""
if 'getRegistrations' not in s:
    assert old in s, 'مش لاقي سطر تسجيل sw.js في index.html'
    s = s.replace(old, new, 1)
s = s.replace('?v=%s' % '0', '?v=%s' % '0')
open(p, 'w', encoding='utf-8').write(s)
print('index.html: تسجيل مشروط')
PY

# ٣) بصمات الكاش.
python3 - "$DST" "$BUILD" <<'PY'
import re, sys, pathlib
dst, build = sys.argv[1], sys.argv[2]
idx = pathlib.Path(dst) / 'index.html'
s = idx.read_text(encoding='utf-8')
s = re.sub(r'\?v=\d+', '?v=%s' % build, s)
idx.write_text(s, encoding='utf-8')
sw = pathlib.Path(dst) / 'sw.js'
t = sw.read_text(encoding='utf-8')
t = re.sub(r"STAMPED_BUILD = '\d+'", "STAMPED_BUILD = '%s'" % build, t)
sw.write_text(t, encoding='utf-8')
print('stamps ->', build)
PY

# ٣ب) بصمة الباندل نفسه: `main.dart.js` بيتنشر من غير `?v=`، فالمتصفح
#     بيفضل يشغّل باندل قديم من الكاش بعد أي نشر (واجهة جديدة + كود قديم =
#     خليط). بنبصمه في الـbootstrap، وده بيغيّر عنوان الملف فيتنزّل من جديد.
python3 - "$DST" "$BUILD" <<'PYB'
import sys, pathlib
dst, build = sys.argv[1], sys.argv[2]
p = pathlib.Path(dst) / 'flutter_bootstrap.js'
s = p.read_text(encoding='utf-8')
if 'main.dart.js?v=' not in s:
    s = s.replace('main.dart.js', 'main.dart.js?v=%s' % build)
    p.write_text(s, encoding='utf-8')
    print('bootstrap: main.dart.js?v=%s' % build)
else:
    print('bootstrap: البصمة موجودة بالفعل')
PYB

# ٤) الحارس: الـbootstrap مازال فيه serviceWorkerUrl في Flutter 3.50
#    (مفيش --pwa-strategy)، فبنمنع النشر لو الملف اللي بيسجّله موجود،
#    وبنطبع تحذير واضح لو النص رجع.
if grep -q "serviceWorkerUrl" "$DST/flutter_bootstrap.js"; then
  echo "WARN: flutter_bootstrap.js فيه serviceWorkerUrl (متوقع في Flutter 3.50) — الملف اللي بيسجّله ممسوح، فالتسجيل هيفشل بهدوء."
fi

cd /workspace/mweb
git add -A
git -c user.email=agent@instinct -c user.name=instinct commit -q -m "preview: build $BUILD"
TOKEN=$(cat "$TOKEN_FILE")
git push -q "https://x-access-token:${TOKEN}@github.com/a01149396122a-gif/messenger-web.git" HEAD:gh-pages
echo "PUBLISHED $BUILD"

# نسخة ثابتة لكل بيلد (ما تتغيّرش بعد كده).
bash /workspace/publish_immutable.sh "$BUILD"

# خطوة إلزامية: هاش الباندل الحي لازم يساوي هاش اللي اتبنى.
bash /workspace/verify_publish.sh "$BUILD"
