// أداء: دخول الفقاعة الجديدة بـFadeTransition/SlideTransition/ScaleTransition
// من غير `Opacity` (saveLayer لكل فقاعة) ومن غير `AnimatedBuilder` (بناء Dart
// كل فريم)، والمؤقّت بيتلغي في dispose.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/bubble_enter.dart';
import 'package:messenger/theme/app_theme.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
);

void main() {
  testWidgets('الفقاعة الصادرة: مفيش Opacity، والحركة بتخلص لظهور كامل',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      BubbleEnter(fresh: true, outgoing: true, child: const Text('أهلاً')),
    ));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(BubbleEnter),
        matching: find.byType(Opacity),
      ),
      findsNothing,
      reason: 'Opacity بيفتح saveLayer للفقاعة كلها أثناء الحركة',
    );
    final FadeTransition fade = tester.widget<FadeTransition>(
      find.descendant(
        of: find.byType(BubbleEnter),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(fade.opacity.value, 1.0);
    expect(
      find.descendant(
        of: find.byType(BubbleEnter),
        matching: find.byType(ScaleTransition),
      ),
      findsOneWidget,
      reason: 'الصادر بيتكبّر من 0.94 لـ1',
    );
  });

  testWidgets('فقاعة قديمة: مفيش أي طبقة زيادة', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      BubbleEnter(fresh: false, outgoing: true, child: const Text('قديمة')),
    ));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(BubbleEnter),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    expect(find.text('قديمة'), findsOneWidget);
  });

  testWidgets('التأخير بيتلغي لو الفقاعة اتشالت قبل ما تبدأ',
      (WidgetTester tester) async {
    int entered = 0;
    await tester.pumpWidget(_wrap(
      BubbleEnter(
        fresh: true,
        outgoing: false,
        delay: const Duration(milliseconds: 300),
        onEntered: () => entered++,
        child: const Text('متأخرة'),
      ),
    ));
    // اتشالت من الشجرة قبل ما التأخير يخلص.
    await tester.pumpWidget(_wrap(const Text('مكانها')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(entered, 0, reason: 'onEntered اتنادى على فقاعة مش موجودة');
  });

  testWidgets('الإزاحة بالبكسل مش نسبة من حجم الفقاعة',
      (WidgetTester tester) async {
    // `SlideTransition` بياخد الـOffset كنسبة من حجم الابن: 0.18 على فقاعة
    // ٨٠٠px = ١٤٤px، يعني الفقاعة تطير من تحت الشاشة.
    await tester.pumpWidget(_wrap(
      BubbleEnter(
        fresh: true,
        outgoing: true,
        child: Container(height: 800, width: 300, color: const Color(0xFF223344)),
      ),
    ));
    await tester.pump();

    // أكتر من Transform جوه الفقاعة (ScaleTransition كمان بيرسم واحد)،
    // فبناخد أكبر إزاحة رأسية.
    final Iterable<Transform> transforms = tester.widgetList<Transform>(
      find.descendant(
        of: find.byType(BubbleEnter),
        matching: find.byType(Transform),
      ),
    );
    double dy = 0;
    for (final Transform t in transforms) {
      final double y = t.transform.getTranslation().y;
      if (y.abs() > dy.abs()) dy = y;
    }
    expect(dy, lessThanOrEqualTo(20),
        reason: 'الإزاحة ${dy.toStringAsFixed(1)}px — نسبة من ارتفاع ٨٠٠px مش ١٦px');
  });
}
