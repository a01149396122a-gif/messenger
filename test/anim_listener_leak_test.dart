import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/bubble_enter.dart';
import 'package:messenger/design/widgets/pulse_dot.dart';
import 'package:messenger/theme/app_theme.dart';

/// تسريب مستمعين في الحركات الصغيرة.
///
/// العيب: `CurvedAnimation` كانت بتتعمل جوه `build()`. كل واحدة منها بتسجّل
/// مستمع على نفس الـ`AnimationController`، ومحدش بيشيله، فكل إعادة بناء
/// بتسيب مستمع دايم على الـcontroller.
///
/// الاختبار بيقيس السبب نفسه: كائن الحركة لازم يفضل **نفس الكائن** بعد أي
/// rebuild. لو اتعمل من جديد، الهوية بتختلف والاختبار بيفشل.

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, widget) => Directionality(
        textDirection: TextDirection.rtl,
        child: widget ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  testWidgets('BubbleEnter: منحنى الحركة بيتعمل مرة واحدة مش كل rebuild',
      (WidgetTester tester) async {
    final rebuilds = ValueNotifier<int>(0);
    addTearDown(rebuilds.dispose);

    await tester.pumpWidget(_app(
      ValueListenableBuilder<int>(
        valueListenable: rebuilds,
        // مش const عن قصد: الودجت لازم تتبني من جديد فعلًا في كل مرة،
        // وإلا الـelement بيقصر الطريق ومابيشغّلش build خالص.
        builder: (BuildContext context, int value, Widget? child) => BubbleEnter(
          fresh: true,
          outgoing: true,
          child: SizedBox(width: 120 + value * 0, height: 40),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // الحركة بقت على `FadeTransition` بدل `AnimatedBuilder`: نفس الشرط —
    // نفس الـAnimation (ونفس المستمع الوحيد على الـcontroller) بين الـrebuilds.
    Listenable curve() => tester
        .widget<FadeTransition>(find.descendant(
          of: find.byType(BubbleEnter),
          matching: find.byType(FadeTransition),
        ))
        .opacity;

    final Listenable first = curve();
    for (int i = 1; i <= 5; i++) {
      rebuilds.value = i;
      await tester.pump();
      expect(
        identical(curve(), first),
        isTrue,
        reason: 'rebuild رقم $i عمل CurvedAnimation جديدة = مستمع زيادة '
            'على نفس الـcontroller للأبد',
      );
    }
  });

  testWidgets('PulseDot: منحنى النبض بيتعمل مرة واحدة مش كل rebuild',
      (WidgetTester tester) async {
    final rebuilds = ValueNotifier<int>(0);
    addTearDown(rebuilds.dispose);

    await tester.pumpWidget(_app(
      ValueListenableBuilder<int>(
        valueListenable: rebuilds,
        builder: (BuildContext context, int value, Widget? child) =>
            PulseDot(child: SizedBox(width: 12 + value * 0, height: 12)),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));

    Animation<double> opacity() => tester
        .widget<FadeTransition>(find.descendant(
          of: find.byType(PulseDot),
          matching: find.byType(FadeTransition),
        ))
        .opacity;

    final Animation<double> first = opacity();
    for (int i = 1; i <= 5; i++) {
      rebuilds.value = i;
      await tester.pump();
      expect(
        identical(opacity(), first),
        isTrue,
        reason: 'rebuild رقم $i عمل CurvedAnimation جديدة = مستمع زيادة '
            'على نفس الـcontroller للأبد',
      );
    }

    // النبض شغال على طول (forward/reverse)، فلازم نقفله قبل نهاية الاختبار.
    await tester.pumpWidget(_app(const SizedBox.shrink()));
  });
}
