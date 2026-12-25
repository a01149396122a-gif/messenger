// عطلين من فحص الكود:
// ١) فتح ملف من المعرض على الويب: اللينك الموقّع كان بيتجاب بـawait بعد
//    اللمسة، والمتصفح بيمنع التنقّل فمفيش حاجة بتفتح.
// ٢) نجمة التمييز في العارض: لو فشلت، مفيش أي حاجة بتحصل — الزرار بيبان ميت.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('المعرض بيجهّز لينك الملف قبل اللمسة ويفتح من الكاش', () {
    final source =
        File('lib/features/chat/media_gallery_screen.dart').readAsStringSync();
    expect(source.contains('onPointerDown: (_) => _prefetchSignedUrl'),
        isTrue,
        reason: 'التجهيز على نزول الصباع اتشال');
    expect(source.contains('_signedUrls[path] ??'), isTrue,
        reason: 'الفتح رجع يستنى الشبكة بعد اللمسة');
  });

  test('نجمة العارض بتقول للمستخدم لما تفشل', () {
    final source = File('lib/features/chat/media_viewer.dart').readAsStringSync();
    expect(source.contains('مش قادر أعدّل النجمة'), isTrue,
        reason: 'رسالة فشل النجمة اتشالت');
  });
}
