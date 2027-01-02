import 'dart:async';

import 'media_service.dart';

/// نسخة غير-ويب: مفيش لصق/إفلات ملفات من المتصفح.
class WebFileIntake {
  WebFileIntake._();

  static final WebFileIntake instance = WebFileIntake._();

  Stream<PickedMedia> get files => const Stream<PickedMedia>.empty();

  /// غير-ويب: مفيش رفض من المتصفح.
  Stream<String> get rejections => const Stream<String>.empty();

  void start() {}
}
