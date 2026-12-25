// عطل: المشاركة على الويب كانت بتجيب بايتات الملف **بعد** اللمسة، فنافذة
// اللمسة بتقفل والمتصفح يرفض navigator.share، والمستخدم ياخد «المشاركة
// مش متاحة» وهو بيدعمها.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('الويب بيجهّز البايتات قبل اللمسة ويستخدمها في المشاركة', () {
    final source =
        File('lib/features/chat/media_io_web.dart').readAsStringSync();
    expect(source.contains('prefetchShareBytes'), isTrue);
    expect(source.contains('_shareBytes[url] ??'), isTrue,
        reason: 'المشاركة رجعت تجيب البايتات بعد اللمسة');
  });

  test('المنصات التانية ليها نفس الدالة (no-op) عشان الكود يتكتب مرة', () {
    for (final path in <String>[
      'lib/features/chat/media_io_stub.dart',
      'lib/features/chat/media_io_android.dart',
    ]) {
      expect(File(path).readAsStringSync().contains('prefetchShareBytes'),
          isTrue,
          reason: path);
    }
  });

  test('العارض بيجهّز العنصر اللي واقف عليه', () {
    final source = File('lib/features/chat/media_viewer.dart').readAsStringSync();
    expect(source.contains('media_io.prefetchShareBytes'), isTrue);
  });
}
