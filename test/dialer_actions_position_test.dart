// مكان زرار الاتصال: ملزوق تحت آخر صف في اللوحة بمسافة صغيرة، والفراغ
// الفاضي كله بينزل تحت الزرار. قبل كده كان مثبّت على حافة الشاشة، فكان
// فيه ~٢٩٠px فراغ بين آخر صف والزرار على ٤١٢.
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
      // والفراغ الفاضي تحت الزرار، مش بينه وبين اللوحة.
      final double belowButton =
          tester.getRect(find.byType(Scaffold)).bottom - callIcon.bottom;
      expect(belowButton, greaterThan(100),
          reason: 'مفيش فراغ تحت الزرار — يبقى الفراغ اتحشر فوقه');
    });
  }

  testWidgets('صفوف اللوحة فضلت ٨٨dp على ٤١٢', (WidgetTester tester) async {
    await _pump(tester, const Size(412, 915));
    final Rect first = tester.getRect(find.byKey(const Key('dial-key-1')));
    final Rect second = tester.getRect(find.byKey(const Key('dial-key-4')));
    expect(second.top - first.top, 88,
        reason: 'ارتفاع الصف اتغيّر — قياس الـAPK هو ٨٨dp');
  });
}
