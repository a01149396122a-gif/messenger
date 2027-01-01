import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/design/widgets/bubble_enter.dart';

/// حركة الرسايل الجديدة (صف ٧ و٩) والتكات (١١ و١٢) والشارة (٢١ و٢٢):
/// العنصر الجديد بس هو اللي بيتحرك، والقديم مابيتحطش عليه أي طبقة.

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, widget) => Directionality(
        textDirection: TextDirection.rtl,
        child: widget ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  testWidgets('فقاعة جديدة: بتبدأ مش ظاهرة وبتبان في 200ms', (tester) async {
    await tester.pumpWidget(_app(
      const BubbleEnter(
        fresh: true,
        outgoing: true,
        child: SizedBox(width: 120, height: 40),
      ),
    ));

    // أول فريم: مش ظاهرة بالكامل.
    await tester.pump();
    final opacity = tester.widget<FadeTransition>(find.descendant(
      of: find.byType(BubbleEnter),
      matching: find.byType(FadeTransition),
    ));
    expect(opacity.opacity.value, lessThan(1));

    await tester.pumpAndSettle();
    final settled = tester.widget<FadeTransition>(find.descendant(
      of: find.byType(BubbleEnter),
      matching: find.byType(FadeTransition),
    ));
    expect(settled.opacity.value, 1);
  });

  testWidgets('فقاعة قديمة: مفيش أي طبقة حركة حواليها', (tester) async {
    await tester.pumpWidget(_app(
      const BubbleEnter(
        fresh: false,
        outgoing: false,
        child: SizedBox(width: 120, height: 40),
      ),
    ));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(BubbleEnter),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(BubbleEnter),
        matching: find.byType(Transform),
      ),
      findsNothing,
    );
  });

  testWidgets('مفتاح الحركة مقفول: الفقاعة الجديدة بتبان على طول', (tester) async {
    setMotionEnabled(false);
    addTearDown(() => setMotionEnabled(true));

    await tester.pumpWidget(_app(
      const BubbleEnter(
        fresh: true,
        outgoing: true,
        child: SizedBox(width: 120, height: 40),
      ),
    ));
    await tester.pump();

    final opacity = tester.widget<FadeTransition>(find.descendant(
      of: find.byType(BubbleEnter),
      matching: find.byType(FadeTransition),
    ));
    expect(opacity.opacity.value, 1);
  });
}
