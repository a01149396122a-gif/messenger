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
git fetch -q origin main
if [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]; then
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

# كسر الكاش: GitHub Pages بيبعت main.dart.js بـmax-age=600، فالمستخدم ممكن
# يشغّل كود أقدم من اللي في version.json لحد 10 دقايق بعد النشر. بنحط رقم
# البناء في الـquery فكل بناء بيبقى URL جديد.
BUILD_NUMBER="$(sed -n 's/^version: .*+\([0-9]*\)$/\1/p' pubspec.yaml)"
if [ -n "$BUILD_NUMBER" ]; then
  sed -i "s#main\.dart\.js#main.dart.js?v=${BUILD_NUMBER}#g; s#flutter_bootstrap\.js#flutter_bootstrap.js?v=${BUILD_NUMBER}#g" build/web/index.html
  echo "cache-bust: v=${BUILD_NUMBER}"

  # رقم البناء جوه الـservice worker كمان: الكاش اسمه rasael-<رقم>، ونص
  # sw.js نفسه بيتغيّر مع كل بناء — يعني المتصفح بيعمل تحديث للـSW،
  # وactivate بيشيل كاش كل بناء قديم. من غير السطر ده نص السكريبت بيفضل
  # زي ما هو، فالمتصفح مش بيلاحظ بناء جديد والكاش القديم بيفضل.
  sed -i "s#__SW_BUILD__#${BUILD_NUMBER}#g" build/web/sw.js
  grep -q "const STAMPED_BUILD = '${BUILD_NUMBER}'" build/web/sw.js \
    && echo "sw build: ${BUILD_NUMBER}" \
    || { echo "تحذير: رقم البناء ماتحطش في build/web/sw.js" >&2; exit 1; }
fi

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
rm -rf ../mweb/canvaskit   # canvaskit من gstatic، مش من موقعنا
