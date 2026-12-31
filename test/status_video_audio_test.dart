import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/status/status_image.dart';

/// العيب: فيديو الحالة كان **مكتوم على كل المنصات دايمًا** (`setVolume(0)`
/// من غير شرط) و**بيلف** (`setLooping(true)`) — فحالة فيديو بصوت كانت
/// بتتفرج من غير صوت، واللوب كان بيرجّع الفيديو من الأول والشريط مكمّل.
void main() {
  group('صوت فيديو الحالة', () {
    test('على الموبايل من غير كتم: الصوت شغال', () {
      expect(statusVideoVolume(web: false, muted: false), 1.0);
    });

    test('على الويب: مكتوم — شرط التشغيل التلقائي في المتصفح', () {
      expect(statusVideoVolume(web: true, muted: false), 0.0);
    });

    test('المستخدم كاتم صاحب الحالة: مكتوم على أي منصة', () {
      expect(statusVideoVolume(web: false, muted: true), 0.0);
      expect(statusVideoVolume(web: true, muted: true), 0.0);
    });
  });
}
