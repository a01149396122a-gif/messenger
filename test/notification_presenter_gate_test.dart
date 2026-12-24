import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// بوابة على مسار الإشعارات: مفيش عرض إشعار من برّه الـpresenter.
///
/// السكربت نفسه في `scripts/check_notification_presenter.sh`، والاختبار ده
/// بيشغّله مع كل `flutter test` عشان الفصل مايتهدّش في صمت: واحد بيحوّل
/// مكان للتاني، والتاني بيفضل على المكتبة — والنتيجة إشعارين لنفس الرسالة.
void main() {
  test('كل عرض إشعار بيمر على NotificationPresenterSelector', () {
    final ProcessResult result = Process.runSync(
      'bash',
      <String>['scripts/check_notification_presenter.sh'],
    );
    expect(
      result.exitCode,
      0,
      reason: '${result.stdout}${result.stderr}',
    );
  });
}
