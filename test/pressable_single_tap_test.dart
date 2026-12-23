import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/settings/settings_widgets.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/widgets/design/app_button.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Center(child: child)),
      ),
    );

/// ضغطة حقيقية: الصباع تنزل، تعدّي كام فريم (زي أي تليفون)، وبعدين تترفع.
/// `tester.tap` بتبعت النزول والرفع في نفس الفريم، فمش بتشوف أي إعادة بناء
/// بينهم — وده اللي بيخلي العيب يعدي في التست ويفشل على الجهاز.
Future<void> _realTap(WidgetTester t, Finder f) async {
  final TestGesture g = await t.startGesture(t.getCenter(f));
  await t.pump(const Duration(milliseconds: 40));
  await t.pump(const Duration(milliseconds: 40));
  await g.up();
  await t.pumpAndSettle();
}

void main() {
  testWidgets('settingsPrimaryButton: ضغطة حقيقية = تنفيذ واحد',
      (WidgetTester t) async {
    int calls = 0;
    await t.pumpWidget(_wrap(Builder(
      builder: (BuildContext c) => settingsPrimaryButton(c,
          label: 'حفظ', onPressed: () => calls++),
    )));
    await _realTap(t, find.text('حفظ'));
    expect(calls, 1, reason: 'الضغطة بتتاكل لما الشجرة تتبني تاني تحت الصباع');
  });

  testWidgets('AppButton: ضغطة حقيقية = تنفيذ واحد', (WidgetTester t) async {
    int calls = 0;
    await t.pumpWidget(_wrap(AppButton(label: 'إرسال', onPressed: () => calls++)));
    await _realTap(t, find.byType(AppButton));
    expect(calls, 1);
  });
}
