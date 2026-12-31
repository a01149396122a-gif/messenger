#!/usr/bin/env bash
#
# بوابة على مسار عرض الإشعارات.
#
# ليه: لما أكتر من مكان بيعرض إشعار، واحد بيتحوّل للجسر والتاني بيفضل على
# المكتبة — والنتيجة إشعارين لنفس الرسالة (كارت من هنا وكارت من هناك)، أو
# إشعار بيفضل في الدرج بعد ما الرسالة تتشال. الاختيار لازم يبقى في مكان
# واحد: NotificationPresenterSelector.
#
# المسموح:
#   * Direct plugin display belongs to LegacyFlNotificationPresenter only.
#   * `showMessageNotification` من lib/data/notifications/native_notification_presenter.dart
#     بس (عن طريق الجسر)، أو من native_notification_bridge.dart نفسه.
#
set -euo pipefail

fail=0

report() {
  echo "✗ $1"
  fail=1
}

# 1) مفيش _plugin.show( برّه تنفيذ المسار القديم.
bad_plugin_show=$(grep -Ern --include='*.dart' '(_plugin|plugin)[[:space:]]*\.[[:space:]]*show[[:space:]]*\(' lib/ \
  | grep -v '^lib/data/notifications/legacy_fl_notification_presenter\.dart:' || true)
if [ -n "$bad_plugin_show" ]; then
  report "نداء مباشر على flutter_local_notifications برّه المسار القديم:"
  echo "$bad_plugin_show"
fi

# 2) النداء الأصلي لعرض رسالة بيتنادى من الـpresenter بس.
#
# بنفحص اسم الطريقة واسم القناة، مش `invokeMethod<Object?>(` العام: النمط
# العام بيلقط أي نداء قناة متعدد السطور (زي `getStickerPack` في
# sticker_repository.dart)، والبوابة كانت حمرا من ٢٦ ديسمبر بسبب false
# positive واحد زي ده، يعني إشارة «أخضر» على الفرع مالهاش معنى.
# سطور الكومنت مستبعدة: بذكر القناة بالاسم للشرح، مش نداء.
bad_native=$(grep -rn --include='*.dart' \
  -e "'showMessageNotification'" \
  -e "rasayel/native_bridge" lib/ \
  | grep -v '^lib/data/native_notification_bridge\.dart:' \
  | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(///|//|\*)' || true)
if [ -n "$bad_native" ]; then
  report "نداء مباشر على showMessageNotification برّه الجسر:"
  echo "$bad_native"
fi

# 3) مفيش مسار تاني بيستخدم الجسر لعرض رسالة بدل الـpresenter.
bad_bridge_show=$(grep -rn --include='*.dart' 'showMessageWithStatus(' lib/ \
  | grep -v '^lib/data/native_notification_bridge\.dart:' \
  | grep -v '^lib/data/notifications/native_notification_presenter\.dart:' || true)
if [ -n "$bad_bridge_show" ]; then
  report "عرض رسالة عن طريق الجسر من برّه NativeNotificationPresenter:"
  echo "$bad_bridge_show"
fi

if [ "$fail" -ne 0 ]; then
  echo
  echo "كل عرض لازم يمر على NotificationPresenterSelector (lib/data/notifications/)."
  exit 1
fi

echo "✓ مسار الإشعارات نضيف: كل عرض بيمر على الـpresenter."
