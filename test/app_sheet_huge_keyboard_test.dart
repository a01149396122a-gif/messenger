import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_motion.dart';
import 'package:messenger/theme/app_theme.dart';

/// سقف الشيت لما الكيبورد يكبر: `maxHeight = height*0.9 - keyboard` من غير
/// حد أدنى بيطلع **سالب** لو الكيبورد أكبر من ٩٠٪ من الشاشة (شاشة قصيرة +
/// كيبورد كبير + مقياس خط). `BoxConstraints` بترفض القيمة دي، فالشيت
/// مابيتبنيش خالص.
void main() {
  Widget host() => MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => Center(
              child: ElevatedButton(
                onPressed: () => showAppSheet<void>(
                  context: context,
                  builder: (_) => const SizedBox(
                    height: 200,
                    child: Center(child: Text('محتوى الشيت')),
                  ),
                ),
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      );

  testWidgets('كيبورد ٨٠٠ من ٨٤٤: الشيت بيتبني من غير استثناء',
      (WidgetTester tester) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(host());
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 800);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull,
        reason: 'سقف سالب = BoxConstraints بيرمي في الـdebug');
    expect(find.text('محتوى الشيت'), findsOneWidget);

    final Iterable<BoxConstraints> ceilings = tester
        .widgetList<ConstrainedBox>(find.byType(ConstrainedBox))
        .map((ConstrainedBox box) => box.constraints);
    expect(
      ceilings.every((BoxConstraints c) => c.maxHeight >= 0),
      isTrue,
      reason: 'مفيش أي قيد بسقف سالب في الشجرة',
    );
    // الحد الأدنى المعقول: الشيت بيفضل ظاهر مش بيتصفّر.
    expect(
      ceilings.any((BoxConstraints c) => c.maxHeight == 120),
      isTrue,
      reason: 'السقف بيتقصّ عند Space.u120 بدل ما يبقى سالب',
    );
  });

  testWidgets('كيبورد عادي ٣٠٠: السقف زي ما هو (٩٠٪ − الكيبورد)',
      (WidgetTester tester) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(host());
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    final Iterable<double> heights = tester
        .widgetList<ConstrainedBox>(find.byType(ConstrainedBox))
        .map((ConstrainedBox box) => box.constraints.maxHeight);
    expect(
      heights.any((double h) => (h - (844 * 0.9 - 300)).abs() < 0.5),
      isTrue,
      reason: 'الحالة العادية ما اتغيرتش بالـclamp',
    );
  });
}
