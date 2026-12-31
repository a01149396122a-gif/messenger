import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/fx/fx_level.dart';
import 'package:messenger/fx/living_border.dart';

Widget _host({required bool active}) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: LivingBorder(
            active: active,
            color: const Color(0xFF00B58E),
            child: const SizedBox(width: 200, height: 48),
          ),
        ),
      ),
    );

void main() {
  setUp(Fx.reset);

  testWidgets('مش نشط: مفيش حركة', (WidgetTester tester) async {
    await tester.pumpWidget(_host(active: false));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'من غير تركيز مفيش فريمات متجدولة');
  });

  testWidgets('الصمّام off: الودجت موجودة بس الـcontroller واقف',
      (WidgetTester tester) async {
    Fx.set(FxLevel.off);
    await tester.pumpWidget(_host(active: true));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LivingBorder), findsOneWidget,
        reason: 'الشكل يفضل موجود — الحركة بس اللي بتقف');
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'الصمّام مقفول: مفيش فريمات متجدولة');
  });

  testWidgets('الصمّام balanced + تركيز: الحركة بتشتغل', (WidgetTester tester) async {
    await tester.pumpWidget(_host(active: true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isTrue,
        reason: 'مع التركيز والصمّام مفتوح لازم يكون فيه أنيميشن');
    // نوقفها في الآخر عشان التست ما يفضلش معلّق.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('قفل الصمّام وهو شغّال بيوقف الحركة', (WidgetTester tester) async {
    await tester.pumpWidget(_host(active: true));
    await tester.pump(const Duration(milliseconds: 100));
    Fx.set(FxLevel.off);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'قفل الصمّام لازم يوقف الـcontroller فورًا');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
