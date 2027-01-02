// test-quality: ويدجت تست بيقيس عرض التلميح المرسوم في حقل التعليق — الحقل الوحيد اللي تلميحه بيتقصّر لحرف.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_preview_screen.dart';
import 'package:messenger/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final Size screen in <Size>[
    const Size(412, 915), // موبايل
    const Size(1500, 844), // المقاس اللي الفحص بيقيس عليه
  ]) {
  testWidgets('تلميح حقل التعليق بيترسم كامل مش حرف واحد — ${screen.width}',
      (WidgetTester tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: MediaPreviewScreen(
          preview: const SizedBox(width: 200, height: 200),
          name: 'photo.jpg',
          size: 120000,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final Finder hint = find.text('اكتب تعليق…');
    expect(hint, findsOneWidget, reason: 'تلميح الحقل لازم يكون في الشجرة');
    final Size size = tester.getSize(hint);
    // الصندوق اللي التلميح بيتحط جواه = العرض المتاح فعليًا. مقاس الـText
    // لوحده هو عرض النص الطبيعي، فمش بيثبت إن الصندوق واسع.
    final Finder box =
        find.ancestor(of: hint, matching: find.byType(Padding)).first;
    final Size boxSize = tester.getSize(box);
    // ignore: avoid_print
    print('HINT_BOX ${screen.width}: ${boxSize.width} (text ${size.width})');
    expect(
      boxSize.width,
      greaterThan(250),
      reason: 'صندوق التلميح ${boxSize.width}px على ${screen.width} — '
          'لو ضيّق يبقى الحرف بيتقص',
    );
  });
  }
}
