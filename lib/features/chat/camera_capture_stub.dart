import 'package:flutter/widgets.dart';

import '../../data/media_service.dart';

/// غير الويب: كاميرا النظام عبر منتقي الوسائط — نفس المسار القديم بالحرف.
///
/// الموبايل مش محتاج `getUserMedia`: كاميرا النظام بتفتح من `image_picker`
/// وبترجّع ملف، والإذن بيتطلب من نظام التشغيل.
Future<PickedMedia?> captureFromCamera(
  BuildContext context, {
  required bool video,
}) {
  return video
      ? MediaService.instance.pickVideo(camera: true)
      : MediaService.instance.pickImage(camera: true);
}
