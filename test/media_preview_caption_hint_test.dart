// test-quality: ويدجت تست بيقيس عرض التلميح المرسوم في حقل التعليق — الحقل الوحيد اللي تلميحه بيتقصّر لحرف.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_preview_screen.dart';
import 'package:messenger/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('تلميح حقل التعليق بيترسم كامل مش حرف واحد',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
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
    expect(
      size.width,
      greaterThan(60),
      reason: 'عرض التلميح المقيس ${size.width}px — ٨٢.٩px هو عرض النص الطبيعي على ٤١٢، '
          'وأي قيمة تحت ٦٠ معناها إن الحقل ضاغطه',
    );
  });
}
