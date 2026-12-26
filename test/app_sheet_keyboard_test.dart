import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_motion.dart';
import 'package:messenger/theme/app_theme.dart';

/// الكيبورد والـbottom sheets: العيب اللي الاختبار ده بيقفله كان في
/// «إضافة شخص»: الشيت بيفضل مكانه، الكيبورد بيغطيه، والحقل اللي عليه
/// التركيز بس هو اللي بيفضل باين فوق الكيبورد من غير كونتينر.
///
/// السبب إن `showAppSheet` بيفتح بـ`isScrollControlled: true`، وFlutter
/// في الحالة دي مابيزحزحش الشيت لوحده — لازم اللي فاتح الشيت يضيف
/// `viewInsets.bottom` بنفسه. الحل هنا في الـhelper نفسه، فالاختبار
/// بيقيس النتيجة النهائية: محتوى الشيت لازم يبقى فوق الكيبورد.
void main() {
  Widget host(VoidCallback onOpen) => MaterialApp(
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

  testWidgets('الشيت بيطلع فوق الكيبورد بمقدار viewInsets', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(host(() {}));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    final double closedBottom =
        tester.getRect(find.text('محتوى الشيت')).bottom;
    expect(closedBottom, greaterThan(700),
        reason: 'من غير كيبورد المحتوى قريب من حرف الشاشة');

    // الكيبورد بيفتح: ٣٠٠ بكسل من تحت.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    final double openBottom = tester.getRect(find.text('محتوى الشيت')).bottom;
    expect(openBottom, lessThanOrEqualTo(844 - 300),
        reason: 'محتوى الشيت لازم يبقى فوق الكيبورد، مش وراه');
    expect(openBottom, lessThan(closedBottom));
  });

  testWidgets('من غير كيبورد مفيش مسافة سفلية زيادة', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(host(() {}));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    // آخر الشيت لازم يلمس حرف الشاشة (الشيت ملزوق في تحت)، مش يبقى فوقه
    // بمسافة ثابتة — ده اللي كان هيحصل لو الحل كان padding دايم.
    final Rect sheet = tester.getRect(find.byType(SizedBox).last);
    expect(sheet.bottom, closeTo(844, 1));
  });
}
