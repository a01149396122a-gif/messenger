// مكان اللوحة: كلها ملزوقة في آخر الشاشة — الزرار تحت آخر صف مباشرة،
// ومفيش فراغ ميت تحت الزرار. الفراغ كله فوق اللوحة (بين حقل الرقم وأول
// صف)، زي واتساب (لقطة wa_dialer_412).
//
// قبل كده: الفراغ كان تحت الزرار (~١٧٠px على ٣٦٠)، واللوحة طالعة فوق.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(WidgetTester tester, Size size) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const CallDialerScreen(),
  ));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  for (final Size size in <Size>[Size(360, 780), Size(412, 915)]) {
    testWidgets('${size.width.toInt()}: زرار الاتصال تحت آخر صف مباشرة',
        (WidgetTester tester) async {
      await _pump(tester, size);

      // آخر صف في اللوحة (`#` هو آخر مفتاح) ودايرة الاتصال.
      final Rect lastRow = tester.getRect(find.byKey(const Key('dial-key-#')));
      final Rect callIcon = tester.getRect(find.byIcon(Icons.call_rounded));

      expect(callIcon.center.dy, greaterThan(lastRow.bottom),
          reason: 'الزرار طلع فوق آخر صف في اللوحة');
      // المسافة بين آخر صف والزرار = حشوة u16 + نص قطر الدايرة: صغيرة.
      expect(callIcon.center.dy - lastRow.bottom, lessThanOrEqualTo(60),
          reason: 'الزرار بعيد عن آخر صف — الفراغ لسه بينهم');
      // مفيش فراغ ميت تحت الزرار: الزرار آخر حاجة في الشاشة.
      final double belowButton =
          tester.getRect(find.byType(Scaffold)).bottom - callIcon.bottom;
      expect(belowButton, lessThanOrEqualTo(40),
          reason: 'فيه فراغ ميت تحت الزرار ($belowButton px) — الزرار لازم '
              'يبقى آخر حاجة، والفراغ كله فوق اللوحة');

      // والمسافة من آخر صف لحد آخر الشاشة صغيرة (الصف + الزرار + الحشوة).
      final double belowLastRow =
          tester.getRect(find.byType(Scaffold)).bottom - lastRow.bottom;
      expect(belowLastRow, lessThanOrEqualTo(130),
          reason: 'اللوحة مش ملزوقة تحت ($belowLastRow px تحت آخر صف)');
    });
  }

  // ٣٢٠ عرض + تكبير خط ١.٣: أضيق حالة بنشتغل عليها. نفس القاعدة لازم
  // تفضل: اللوحة تحت، الزرار آخر حاجة، مفيش فراغ ميت.
  testWidgets('320 مع تكبير ١.٣: اللوحة لسه تحت ومفيش فراغ ميت',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.3),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: const CallDialerScreen(),
    ));
    await tester.pump(const Duration(milliseconds: 400));

    final Rect lastRow = tester.getRect(find.byKey(const Key('dial-key-#')));
    final Rect callIcon = tester.getRect(find.byIcon(Icons.call_rounded));
    final double screenBottom =
        tester.getRect(find.byType(Scaffold)).bottom;

    expect(callIcon.center.dy, greaterThan(lastRow.bottom),
        reason: 'الزرار طلع فوق آخر صف على ٣٢٠');
    expect(screenBottom - callIcon.bottom, lessThanOrEqualTo(40),
        reason: 'فراغ ميت تحت الزرار على ٣٢٠ بتكبير ١.٣');
    expect(screenBottom - lastRow.bottom, lessThanOrEqualTo(140),
        reason: 'اللوحة مش ملزوقة تحت على ٣٢٠ بتكبير ١.٣');
    expect(tester.takeException(), isNull,
        reason: 'overflow على ٣٢٠ بتكبير ١.٣');
  });

  testWidgets('صفوف اللوحة فضلت ٨٨dp على ٤١٢', (WidgetTester tester) async {
    await _pump(tester, const Size(412, 915));
    final Rect first = tester.getRect(find.byKey(const Key('dial-key-1')));
    final Rect second = tester.getRect(find.byKey(const Key('dial-key-4')));
    expect(second.top - first.top, 88,
        reason: 'ارتفاع الصف اتغيّر — قياس الـAPK هو ٨٨dp');
  });
}
