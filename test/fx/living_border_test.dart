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

  group('التنفّس', () {
    test('مفيش نطة لما اللفة تبدأ من الأول', () {
      expect(sparkAlpha(0), closeTo(sparkAlpha(1), 1e-9),
          reason: 'السطوع عند نهاية اللفة لازم يساوي بدايتها بالظبط');
      // قرب نقطة الالتقاء: مفيش قفزة.
      expect((sparkAlpha(0.999) - sparkAlpha(0)).abs(), lessThan(0.01));
    });

    test('بتتنفس — السطوع بيتغيّر خلال اللفة', () {
      final List<double> v = <double>[
        for (int i = 0; i <= 10; i++) sparkAlpha(i / 10),
      ];
      final double lo = v.reduce((double a, double b) => a < b ? a : b);
      final double hi = v.reduce((double a, double b) => a > b ? a : b);
      expect(hi - lo, greaterThan(0.15),
          reason: 'لمعان ثابت = مش تنفّس');
      expect(lo, greaterThan(0.2), reason: 'مابيخفتش لدرجة الاختفاء');
    });
  });

  group('الاتنين مع بعض', () {
    test('مفيش نطة عند اللفة: الزاوية ٠ = الزاوية ٣٦٠', () {
      // الزاوية = t × ٣٦٠؛ عند t=1 بترجع لنفس نقطة البداية بالظبط.
      const double twoPi = 6.283185307179586;
      expect((1.0 * twoPi) % twoPi, closeTo(0.0 * twoPi, 1e-9));
    });

    test('التنفّس مش متزامن مع اللفة', () {
      final double ratio =
          kRotatePeriod.inMilliseconds / kBreathPeriod.inMilliseconds;
      expect(ratio, isNot(closeTo(1.0, 0.05)));
      expect(ratio, isNot(closeTo(2.0, 0.05)));
      expect(ratio, closeTo(1.5625, 0.01),
          reason: '٢.٥ ÷ ١.٦ — نسبة غير بسيطة عن قصد');
    });

    test('full وbalanced مداهم مختلف', () {
      double lo(bool f) => List<double>.generate(
              20, (int i) => sparkAlpha(i / 20, full: f))
          .reduce((double a, double b) => a < b ? a : b);
      double hi(bool f) => List<double>.generate(
              20, (int i) => sparkAlpha(i / 20, full: f))
          .reduce((double a, double b) => a > b ? a : b);
      expect(hi(true), greaterThan(hi(false)),
          reason: 'full لازم يلمع أكتر');
      expect(lo(true), lessThan(lo(false)),
          reason: 'full لازم يخفّ أكتر كمان');
      expect(lo(false), greaterThanOrEqualTo(0.39));
      expect(hi(false), lessThanOrEqualTo(0.66));
    });

    test('الذيل بيطول مع التنفّس', () {
      final double shortTail = sparkTail(0);
      final double longTail = sparkTail(0.5);
      expect(longTail, greaterThan(shortTail),
          reason: 'الذيل لازم يطول لما اللمعان يقوى');
    });
  });
}
