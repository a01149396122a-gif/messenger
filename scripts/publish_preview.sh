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

# مفتاح الكاش = بصمة الباندل نفسه، مش رقم البناء (نفس منطق tool/deploy_web.sh).
#
# رقم البناء في العنوان (?v=292) كان بيخلّي كل نشر عنوان جديد وكاش SW جديد،
# والمتصفح بينزّل الـ1.73 ميجا بتوع main.dart.js تاني حتى لو الملف زي ما هو.
# بالبصمة: نفس الملف ⇒ نفس العنوان ⇒ نفس كاش الـSW ⇒ صفر تنزيل.
BUNDLE_SHA=$(sha256sum "$SRC/main.dart.js" | cut -d' ' -f1)
[ "${#BUNDLE_SHA}" -eq 64 ] || { echo "FAIL: مقدرتش أحسب بصمة الباندل ($BUNDLE_SHA)"; exit 1; }
STAMP="${BUNDLE_SHA:0:12}"
echo "stamp: $STAMP (بناء $BUILD)"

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

# ── بوابة النشر ─────────────────────────────────────────────────────────
# البريفيو هو المسار اللي بيتنشر فعلًا (deploy_web.sh للجذر بس ومربوط بـmain)،
# فالبوابة لازم تكون هنا وإلا تبقى بوابة على مسار مش مستخدم.
# المخرج الطارئ: RELEASE_GATE_BYPASS=1 — والسبب يتكتب في وصف النشر.
if [ "${RELEASE_GATE_BYPASS:-0}" = "1" ]; then
  echo "⚠️  RELEASE_GATE_BYPASS=1 — بوابة النشر اتخطّت. السبب لازم يتكتب في وصف النشر." >&2
else
  python3 scripts/release_gate.py --new-bundle "$SRC/main.dart.js" || {
    echo "خطأ: بوابة النشر رفضت البناء — مفيش نشر بريفيو. (المخرج الطارئ: RELEASE_GATE_BYPASS=1)" >&2
    exit 1
  }
fi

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

# ٣) بصمات الكاش — بصمة الباندل (sha256)، مش رقم البناء.
#
# الفرق العملي: رقم البناء بيتغيّر مع كل نشر، فالبصمة اللي في العنوان
# واسم كاش الـSW كانوا بيتغيّروا معاه، والـ1.73 ميجا بتوع main.dart.js
# كانوا بيتنزّلوا من الشبكة كل نشر. بالبصمة، الباندل اللي ما اتغيّرش
# بيفضل بنفس العنوان ونفس الكاش، فمفيش تنزيل.
python3 - "$DST" "$STAMP" <<'PY'
import re, sys, pathlib
dst, stamp = sys.argv[1], sys.argv[2]
idx = pathlib.Path(dst) / 'index.html'
s = idx.read_text(encoding='utf-8')
s = re.sub(r'\?v=[A-Za-z0-9._-]+', '?v=%s' % stamp, s)
# الـpreload لازم ياخد نفس البصمة: لو فضل main.dart.js من غير ?v=،
# المتصفح بيحمّله مرة للـpreload ومرة تانية للـbootstrap = تنزيلين.
s = re.sub(r'href="main\.dart\.js(\?v=[^"]*)?"', 'href="main.dart.js?v=%s"' % stamp, s)
idx.write_text(s, encoding='utf-8')
sw = pathlib.Path(dst) / 'sw.js'
t = sw.read_text(encoding='utf-8')
t = re.sub(r"STAMPED_BUILD = '[A-Za-z0-9._-]+'", "STAMPED_BUILD = '%s'" % stamp, t)
sw.write_text(t, encoding='utf-8')
print('stamps ->', stamp)
PY

# ٣ب) بصمة الباندل نفسه: `main.dart.js` بيتنشر من غير `?v=`، فالمتصفح
#     بيفضل يشغّل باندل قديم من الكاش بعد أي نشر (واجهة جديدة + كود قديم =
#     خليط). بنبصمه في الـbootstrap بنفس بصمة الباندل، فالعنوان بيتغيّر
#     بس لما الملف نفسه يتغيّر.
python3 - "$DST" "$STAMP" <<'PYB'
import re, sys, pathlib
dst, stamp = sys.argv[1], sys.argv[2]
p = pathlib.Path(dst) / 'flutter_bootstrap.js'
s = p.read_text(encoding='utf-8')
if re.search(r'main\.dart\.js\?v=', s):
    s = re.sub(r'main\.dart\.js\?v=[A-Za-z0-9._-]+', 'main.dart.js?v=%s' % stamp, s)
    print('bootstrap: بصمة محدّثة -> %s' % stamp)
else:
    s = s.replace('main.dart.js', 'main.dart.js?v=%s' % stamp)
    print('bootstrap: main.dart.js?v=%s' % stamp)
p.write_text(s, encoding='utf-8')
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
# المسار نسبي للسكربت نفسه: `/workspace/publish_immutable.sh` مش موجود،
# والنداء القديم كان بيفشل في سكوت بعد ما البريفيو يكون اتنشر خلاص.
bash "$(dirname "$0")/publish_immutable.sh" "$BUILD"

# خطوة إلزامية: هاش الباندل الحي لازم يساوي هاش اللي اتبنى.
# مفيش سكربت منفصل لده (كان `/workspace/verify_publish.sh` ومش موجود)؛
# الفحص نفسه هنا عشان ميبقاش خطوة ناقصة في كل نشر.
LIVE=$(curl -fsS --max-time 120 "https://a01149396122a-gif.github.io/messenger-web/preview/main.dart.js?cache=$(date +%s)" | sha256sum | cut -d' ' -f1)
BUILT_SHA=$(sha256sum "$SRC/main.dart.js" | cut -d' ' -f1)
if [ "$LIVE" != "$BUILT_SHA" ]; then
  echo "FAIL: هاش الباندل الحي ($LIVE) مش زي اللي اتبنى ($BUILT_SHA)"
  exit 1
fi
echo "VERIFIED $BUILD — الباندل الحي مطابق للبناء ($LIVE)"
