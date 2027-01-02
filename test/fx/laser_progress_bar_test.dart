import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/fx/fx_level.dart';
import 'package:messenger/fx/laser_progress_bar.dart';

Widget _host({required bool active}) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: LaserProgressBar(
            value: 0.4,
            color: const Color(0xFF00B58E),
            active: active,
          ),
        ),
      ),
    );

void main() {
  setUp(Fx.reset);

  testWidgets('التسجيل واقف: مفيش حركة', (WidgetTester tester) async {
    await tester.pumpWidget(_host(active: false));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('الصمّام off: الشريط موجود والحركة واقفة',
      (WidgetTester tester) async {
    Fx.set(FxLevel.off);
    await tester.pumpWidget(_host(active: true));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LaserProgressBar), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'الصمّام مقفول: مفيش شعاع متحرك');
  });

  testWidgets('شغّال + صمّام مفتوح: الحركة بتشتغل', (WidgetTester tester) async {
    await tester.pumpWidget(_host(active: true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
