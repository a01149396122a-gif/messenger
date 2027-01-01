// أداء: طبقة الضغط في `Pressable` من غير `saveLayer` وهي ساكنة.
//
// `ColorFiltered` بيبني `RenderColorFiltered` اللي `alwaysNeedsCompositing`
// بتاعته `true` دايمًا، يعني color-filter layer (saveLayer) لكل زرار وصف في
// الشاشة حتى والصبغة شفافة تمامًا. على Mali-G57 MC2 (نواتين شيدر) وشاشة
// 1224×2720 ده يطير ميزانية الإطار (8.33ms على 120Hz) في أي قايمة.
//
// الحارس: عند السكون مفيش `ColorFiltered` في الشجرة ومفيش layer، وعند
// الضغط الصبغة بتظهر — والشجرة ما بتتغيّرش (عيب #١ في KNOWN_BUGS.md).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/pressable.dart';
import 'package:messenger/theme/app_theme.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Center(child: child)),
      ),
    );

RenderPressableTintOverlay _overlay(WidgetTester tester) =>
    tester.renderObject<RenderPressableTintOverlay>(
      find.byType(PressableTintOverlay),
    );

void main() {
  testWidgets('ساكن: مفيش ColorFiltered ومفيش layer', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      Pressable(
        child: const SizedBox(width: 96, height: 48, child: Text('حفظ')),
      ),
    ));
    await tester.pumpAndSettle();

    expect(
      find.byType(ColorFiltered),
      findsNothing,
      reason: 'ColorFiltered بيفتح saveLayer دايمًا، حتى والصبغة شفافة',
    );
    final RenderPressableTintOverlay overlay = _overlay(tester);
    expect(overlay.needsLayer, isFalse);
    expect(overlay.alwaysNeedsCompositing, isFalse,
        reason: 'الـrender object بيطلب compositing وهو ساكن = saveLayer لكل صف');
  });

  testWidgets('تحت الصباع: الصبغة بتظهر، وبعد الرفع بترجع صفر',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      Pressable(
        child: const SizedBox(width: 96, height: 48, child: Text('إرسال')),
      ),
    ));
    await tester.pumpAndSettle();

    final TestGesture gesture =
        await tester.startGesture(tester.getCenter(find.byType(Pressable)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    final RenderPressableTintOverlay overlay = _overlay(tester);
    expect(overlay.color.a, greaterThan(0), reason: 'الصبغة ما ظهرتش');
    expect(overlay.needsLayer, isTrue);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(_overlay(tester).color.a, 0, reason: 'الصبغة فضلت بعد الرفع');
    expect(_overlay(tester).needsLayer, isFalse);
  });
}
