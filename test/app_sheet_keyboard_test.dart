import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_motion.dart';
import 'package:messenger/design/keyboard_inset.dart';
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
  group('قياس كيبورد الويب', _keyboardInsetMath);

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

    // المحتوى لازم يفضل ملزوق في حرف الشيت، مش مرفوع بمسافة الكيبورد
    // (٣٠٠) — ده اللي كان هيحصل لو الحل كان padding دايم. المسافة الوحيدة
    // الباقية هي حشوة التمرير الآمنة (١٦).
    final Rect sheet = tester.getRect(find.byType(SizedBox).last);
    expect(844 - sheet.bottom, lessThan(40),
        reason: 'المسافة السفلية بقت بمقدار كيبورد من غير كيبورد');
  });

  testWidgets('الشيت الطويل بيتسكرول افتراضيًا', (WidgetTester tester) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => Center(
              child: ElevatedButton(
                onPressed: () => showAppSheet<void>(
                  context: context,
                  builder: (_) => Column(
                    children: <Widget>[
                      for (int i = 0; i < 40; i++)
                        SizedBox(height: 60, child: Text('بند $i')),
                    ],
                  ),
                ),
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    // من غير التمرير الافتراضي آخر بند كان بيتقطع من تحت ومفيش طريقة توصله.
    expect(tester.getRect(find.text('بند 39')).top, greaterThan(844));
    await tester.dragUntilVisible(
      find.text('بند 39'),
      find.byType(SingleChildScrollView).last,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('بند 39')).top, lessThan(844));
  });

  testWidgets('الشيت اللي جوّاه قايمة مابيتسكرولش مرتين', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => Center(
              child: ElevatedButton(
                onPressed: () => showAppSheet<void>(
                  context: context,
                  scrollBody: false,
                  builder: (_) => SizedBox(
                    height: 400,
                    child: ListView.builder(
                      itemCount: 40,
                      itemBuilder: (_, int i) =>
                          SizedBox(height: 60, child: Text('صف $i')),
                    ),
                  ),
                ),
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    // تمرير واحد بس: القايمة. مفيش SingleChildScrollView حوالينها.
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(find.byType(Scrollable), findsOneWidget);
  });
}

/// حساب كيبورد الويب: المتصفح مابيبعتش ارتفاع كيبورد، هو بيصغّر
/// `visualViewport`. الرقم = الفرق بين النافذة والجزء المرئي (مع إزاحته).
void _keyboardInsetMath() {
  test('الفرق بين النافذة والـvisual viewport هو ارتفاع الكيبورد', () {
    expect(
      KeyboardInset.compute(innerHeight: 844, visualHeight: 544, offsetTop: 0),
      300,
    );
    expect(
      KeyboardInset.compute(innerHeight: 844, visualHeight: 544, offsetTop: 40),
      260,
    );
    expect(
      KeyboardInset.compute(innerHeight: 844, visualHeight: 844, offsetTop: 0),
      0,
    );
    expect(
      KeyboardInset.compute(innerHeight: 844, visualHeight: 900, offsetTop: 0),
      0,
    );
  });
}
