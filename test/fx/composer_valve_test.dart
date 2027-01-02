import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/fx/fx_level.dart';
import 'package:messenger/fx/living_border.dart';

/// الصمّام لازم يشتغل **جوه الكومبوزر نفسه**، مش في الودجت لوحدها.
/// ده بيحاكي اللي بيحصل في الشات: `active: focused`.
Widget _composerLike({required bool focused}) => MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: LivingBorder(
            active: focused,
            color: const Color(0xFF00B58E),
            radius: 24,
            child: Container(height: 48, width: 300),
          ),
        ),
      ),
    );

void main() {
  setUp(Fx.reset);

  testWidgets('الكومبوزر مش في تركيز: صفر فريمات متجدولة',
      (WidgetTester tester) async {
    await tester.pumpWidget(_composerLike(focused: false));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('تركيز + الصمّام off: الحد ظاهر وساكن',
      (WidgetTester tester) async {
    Fx.set(FxLevel.off);
    await tester.pumpWidget(_composerLike(focused: true));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LivingBorder), findsOneWidget,
        reason: 'الحد يفضل مرسوم — الحركة بس اللي بتقف');
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'الصمّام مقفول: صفر فريمات');
  });

  testWidgets('تركيز + الصمّام مفتوح: الحركة شغالة',
      (WidgetTester tester) async {
    await tester.pumpWidget(_composerLike(focused: true));
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
