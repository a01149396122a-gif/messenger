#!/usr/bin/env bash
# نشر نسخة الويب على gh-pages في ريبو messenger-web.
#
# قواعد ثابتة (اتعلمناها بالطريقة الصعبة):
#  1. ممنوع --no-web-resources-cdn. canvaskit دايمًا من gstatic: النسخة
#     المحلية سابت شاشة المحادثة سودا (الكانفس بيرسم صفر بكسل) والتحميل
#     الأول بقى 90 ثانية بدل 10.
#  2. أي تغيير في web/index.html يتنشر في بناء تجريبي منفصل الأول ويتأكد
#     منه الفحص، مش مع تغييرات تانية.
#  3. البناء لازم يكون من HEAD مطابق لـorigin/main، وسجّل sha256 للباندل.
set -euo pipefail
cd "$(dirname "$0")/.."
# الوضع الجاف: بناء + بوابة، بدون أي نسخ أو رفع. بيخلّي البوابة تتجرّب من
# أي فرع (بما إن الشرط تحت بيربط النشر بـmain) من غير أي أثر جانبي.
DRY_RUN="${DEPLOY_DRY_RUN:-0}"
git fetch -q origin main
if [ "$DRY_RUN" != "1" ] && [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]; then
  echo "HEAD مش مطابق لـorigin/main — اعمل merge/push الأول" >&2
  exit 1
fi
# ملاحظة عن الـservice worker: Flutter 3.50 ما بقاش بيسجّل SW خالص —
# `_flutter.loader.load()` في الـbootstrap بيطلع من غير أي
# `serviceWorkerSettings` (اتأكدت من البناء). النسخ القديمة كانت بتسجّل
# `flutter_service_worker.js` على نفس الـscope بتاع `sw.js` بتاعنا، والاتنين
# بيتنازعوا: سكريبت Flutter بيعمل activate → `unregister()` لنفسه →
# `client.navigate()` لكل التابات، و`serviceWorker.ready` ما بيخلصش في مهلة
# الـ٤ ثواني («prepareServiceWorker took more than 4000ms») → reload تلقائي
# عند الإقلاع وشاشات قديمة. الحارس تحت بيمنع رجوع التسجيل ده، و`sw.js`
# بتاعنا هو المالك الوحيد.
flutter build web --release --base-href /messenger-web/

# كسر الكاش بقى بالبصمة مش برقم البناء (2026-12-27).
#
# كان رقم البناء هو اللي في العنوان (main.dart.js?v=292) والكاش اسمه
# rasael-<رقم البناء>. يعني كل نشر — حتى لو الباندل نفسه ما اتغيّرش ولا
# بايت — كان بيطلع عنوان جديد وكاش جديد، والمتصفح بينزّل الـ1.73 ميجا
# بتوع main.dart.js من الشبكة من أول وجديد.
#
# دلوقتي المفتاح هو sha256 الباندل نفسه: نفس الملف = نفس العنوان = نفس
# كاش الـSW = صفر تنزيل. وأول ما الباندل يتغيّر البصمة بتتغيّر، فالعنوان
# والكاش بيتغيّروا معاها والتنزيل بيحصل مرة واحدة زي ما هو مطلوب.
BUILD_NUMBER="$(sed -n 's/^version: .*+\([0-9]*\)$/\1/p' pubspec.yaml)"
BUNDLE_SHA="$(sha256sum build/web/main.dart.js | cut -d' ' -f1)"
if [ "${#BUNDLE_SHA}" -ne 64 ]; then
  echo "مقدرتش أحسب بصمة الباندل (رجعت: '$BUNDLE_SHA')" >&2
  exit 1
fi
STAMP="${BUNDLE_SHA:0:12}"

sed -i "s#main\.dart\.js#main.dart.js?v=${STAMP}#g; s#flutter_bootstrap\.js#flutter_bootstrap.js?v=${STAMP}#g" build/web/index.html
echo "cache-bust: v=${STAMP} (بصمة الباندل، بناء ${BUILD_NUMBER:-؟})"

# نفس البصمة جوه الـservice worker: الكاش اسمه rasael-<بصمة الباندل>.
# الباندل ما اتغيّرش ⇒ نص sw.js ما بيتغيّرش ⇒ المتصفح مش بيعمل تحديث
# للـSW ولا بيمسح الكاش ⇒ مفيش تنزيل. الباندل اتغيّر ⇒ بصمة جديدة ⇒
# activate بيشيل كاش البصمة القديمة (نفس سلوك «كاش لكل بناء» بالظبط).
sed -i "s#__SW_BUILD__#${STAMP}#g" build/web/sw.js
grep -q "const STAMPED_BUILD = '${STAMP}'" build/web/sw.js \
  && echo "sw cache: rasael-${STAMP}" \
  || { echo "تحذير: بصمة الباندل ماتحطتش في build/web/sw.js" >&2; exit 1; }

# حارس: التسجيل الوحيد المسموح هو `sw.js`. لو الـbootstrap نادى
# `_flutter.loader.load({...})` بمعاملات (يعني فيه serviceWorkerSettings)،
# يبقى Flutter سجّل SW تاني على نفس الـscope والنشر ده هيرجّع مشكلة النسخة
# القديمة. نفشل بدل ما ننشر.
if grep -q "_flutter.loader.load({" build/web/flutter_bootstrap.js 2>/dev/null; then
  echo "خطأ: flutter_bootstrap.js بيسجّل service worker — البناء ده مش ينفع ينشر" >&2
  exit 1
fi
# الملف الفاضي اللي Flutter بيطلّعه بيتشال: مفيش حد بيسجّله، ووجوده على
# الموقع بيدعو لتسجيل تاني بالغلط (وده اللي حصل قبل كده).
rm -f build/web/flutter_service_worker.js

sha256sum build/web/main.dart.js

# ── بوابة النشر ─────────────────────────────────────────────────────────
# لازم تتشغّل هنا، مش على فرع تاني: النشر بيحصل من main ومفيش أي فحص بين
# البناء والرفع. release-gate.yml بيشتغل على integration/next، يعني كان
# منفصل تمامًا عن المسار اللي بينشر فعلًا.
# البوابة بتقارن الباندل الجديد باللايف: أي رمز ميزة ناقص أو أي سلسلة عربية
# ضاعت = وقف النشر.
# مخرج طارئ: RELEASE_GATE_BYPASS=1 — واكتب السبب في وصف النشر.
if [ "${RELEASE_GATE_BYPASS:-0}" = "1" ]; then
  echo "⚠️  RELEASE_GATE_BYPASS=1 — بوابة النشر اتخطّت. السبب لازم يتكتب في وصف النشر." >&2
else
  python3 scripts/release_gate.py --new-bundle build/web/main.dart.js || {
    echo "خطأ: بوابة النشر رفضت البناء — مفيش نشر. (المخرج الطارئ: RELEASE_GATE_BYPASS=1)" >&2
    exit 1
  }
fi

if [ "$DRY_RUN" = "1" ]; then
  BUILD_NO=$(python3 -c "import json;print(json.load(open('build/web/version.json'))['build_number'])")
  echo "DRY-RUN: البوابة عدّت — مفيش نسخ ولا رفع. build=$BUILD_NO branch=$(git rev-parse --abbrev-ref HEAD)"
  exit 0
fi

rm -rf ../mweb/canvaskit   # canvaskit من gstatic، مش من موقعنا
