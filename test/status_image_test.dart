import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_media.dart';
import 'package:messenger/features/status/status_image.dart';

class _FakeMedia extends StatusMedia {
  _FakeMedia(this.url);

  String? url;
  int calls = 0;

  @override
  Future<String?> readUrl(String path) async {
    calls++;
    return url;
  }
}

void main() {
  testWidgets('لينك فاشل: رسالة واضحة وزرار إعادة محاولة بدل شاشة سوداء',
      (tester) async {
    final media = _FakeMedia(null);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: StatusImage(path: 'status/u/qa0040.png', media: media),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مش قادر أحمّل الحالة'), findsOneWidget);
    expect(find.text('جرّب تاني'), findsOneWidget);
    expect(media.calls, 1);

    // إعادة المحاولة بتطلب اللينك تاني، ولو نجح بتعرض الصورة.
    media.url = null;
    await tester.tap(find.text('جرّب تاني'));
    await tester.pumpAndSettle();
    expect(media.calls, 2);
  });
}
