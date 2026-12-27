// تنزيل الميديا على الويب: مسار بديل لما التنزيل المباشر يفشل.
//
// العيب اللي كان: `saveMediaToDevice` بيعمل `fetch` للّينك الموقّع الأول
// عشان يبني blob. لو الـfetch فشل (CORS، تحويل، ملف أكبر من السقف) مفيش
// أي محاولة تنزيل خالص — والرسالة بتقول «جرّب تفتحها في تاب جديد» ومفيش
// في الواجهة حاجة اسمها كده.
//
// بيتشغل بـ: flutter test test/web_download_fallback_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('فيه مسار «فتح في تاب جديد» على الويب', () {
    final web = File('lib/features/chat/media_io_web.dart').readAsStringSync();
    expect(web.contains('Future<bool> openMediaInNewTab(String url)'), isTrue);
    expect(web.contains("target = '_blank'"), isTrue);
    // غير الويب: نفس الاسم موجود عشان الـimport الشرطي يتحل.
    for (final path in <String>[
      'lib/features/chat/media_io_stub.dart',
      'lib/features/chat/media_io_android.dart',
    ]) {
      expect(File(path).readAsStringSync().contains('openMediaInNewTab'), isTrue,
          reason: '$path لازم يعرّف نفس الدالة');
    }
  });

  test('فشل التنزيل بيفتح تاب جديد بدل توست مش إجراء', () {
    final viewer = File('lib/features/chat/media_viewer.dart').readAsStringSync();
    final failAt = viewer.indexOf("if (!ok) {");
    expect(failAt, greaterThan(0));
    final block = viewer.substring(failAt, failAt + 900);
    expect(block.contains('openMediaInNewTab(url)'), isTrue,
        reason: 'الفشل لازم يجرّب المسار البديل');
    expect(block.contains('اتفتحت في تاب جديد'), isTrue);
  });

  test('العنصر ظاهر في قائمة العارض (الويب بس)', () {
    final viewer = File('lib/features/chat/media_viewer.dart').readAsStringSync();
    expect(viewer.contains("'فتح في تاب جديد'"), isTrue);
    final at = viewer.indexOf('_ViewerAction.openInNewTab,');
    expect(at, greaterThan(0));
    final before = viewer.substring(at - 200, at);
    expect(before.contains('kIsWeb'), isTrue,
        reason: 'المسار ده ويب بس — على الموبايل الحفظ بيشتغل');
  });
}
