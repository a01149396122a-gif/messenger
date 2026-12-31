// ضغطة مطوّلة على المسح بتمسح الرقم كله — زي واتساب.
//
// قبل كده كان `IconButton(onPressed: _backspace)` بس: مفيش إيماءة مطوّلة،
// فالمستخدم لازم يدوس مرة لكل رقم. الرقم الطويل (١٥ رقم) كان بيكلّف ١٥
// ضغطة عشان يتصلح غلطة واحدة في أوله.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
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
  testWidgets('ضغطة مطوّلة على المسح بتمسح الرقم كله',
      (WidgetTester tester) async {
    await _pump(tester);

    for (final String digit in <String>['1', '2', '3']) {
      await tester.tap(find.byKey(Key('dial-key-$digit')));
      await tester.pump();
    }
    expect(find.text('123'), findsOneWidget, reason: 'الرقم ما اتكتبش');

    await tester.longPress(find.byTooltip('امسح'));
    await tester.pumpAndSettle();

    expect(find.text('123'), findsNothing,
        reason: 'الضغط المطوّل ما مسحش الرقم كله');
  });

  testWidgets('الضغطة العادية على المسح لسه بتمسح حرف واحد',
      (WidgetTester tester) async {
    await _pump(tester);

    for (final String digit in <String>['1', '2', '3']) {
      await tester.tap(find.byKey(Key('dial-key-$digit')));
      await tester.pump();
    }
    await tester.tap(find.byTooltip('امسح'));
    await tester.pumpAndSettle();

    expect(find.text('12'), findsOneWidget,
        reason: 'الضغطة العادية لازم تشيل حرف واحد بس');
    expect(find.text('123'), findsNothing);
  });
}
