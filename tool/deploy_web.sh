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
flutter build web --release --base-href /messenger-web/

# كسر الكاش: GitHub Pages بيبعت main.dart.js بـmax-age=600، فالمستخدم ممكن
# يشغّل كود أقدم من اللي في version.json لحد 10 دقايق بعد النشر. بنحط رقم
# البناء في الـquery فكل بناء بيبقى URL جديد.
BUILD_NUMBER="$(sed -n 's/^version: .*+\([0-9]*\)$/\1/p' pubspec.yaml)"
if [ -n "$BUILD_NUMBER" ]; then
  sed -i "s#main\.dart\.js#main.dart.js?v=${BUILD_NUMBER}#g; s#flutter_bootstrap\.js#flutter_bootstrap.js?v=${BUILD_NUMBER}#g" build/web/index.html
  echo "cache-bust: v=${BUILD_NUMBER}"
fi

sha256sum build/web/main.dart.js
rm -rf ../mweb/canvaskit   # canvaskit من gstatic، مش من موقعنا
