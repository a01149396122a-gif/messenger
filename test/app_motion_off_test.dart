import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/design/app_motion.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/widgets/design/pulse_dot.dart';

/// حارس مفتاح الحركة: لما الحركة تتقفل (`setMotionEnabled(false)` /
/// `motionLocked`) كل قيمة حركة لازم ترجع صفر/linear/1، وأي شاشة لازم تظهر
/// في حالتها النهائية من أول فريم — مش نصّ متحركة.
void main() {
  tearDown(() => setMotionEnabled(true));

  test('قفل الحركة: كل المدد صفر، كل المنحنيات linear، pressedScale 1', () {
    setMotionEnabled(false);
    expect(motionLocked, isTrue);

    final AppMotion m = activeMotion;

    // كل مدة في التوكنز، واحدة واحدة (مش بس اللي في durations).
    expect(m.fast, Duration.zero);
    expect(m.normal, Duration.zero);
    expect(m.slow, Duration.zero);
    expect(m.skeleton, Duration.zero);
    expect(m.pulse, Duration.zero);
    expect(m.callPulse, Duration.zero);
    expect(m.staggerStep, Duration.zero);
    expect(m.durations, everyElement(Duration.zero));

    // كل منحنى.
    expect(m.standardCurve, Curves.linear);
    expect(m.emphasizedCurve, Curves.linear);
    expect(m.decelerateCurve, Curves.linear);
    expect(m.enterCurve, Curves.linear);
    expect(m.exitCurve, Curves.linear);
    expect(m.popCurve, Curves.linear);
    expect(m.curves, everyElement(Curves.linear));

    expect(m.pressedScale, 1.0);
    expect(m.locked, isTrue);
  });

  test('المفتاح بيرجع زي ما كان لما يتفتح تاني', () {
    setMotionEnabled(false);
    setMotionEnabled(true);
    expect(motionLocked, isFalse);
    expect(activeMotion.normal, AppMotion.base.normal);
    expect(activeMotion.standardCurve, AppMotion.base.standardCurve);
    expect(activeMotion.pressedScale, AppMotion.base.pressedScale);
  });

  testWidgets('الصفحة بتظهر كاملة في حالتها النهائية من أول فريم',
      (WidgetTester tester) async {
    setMotionEnabled(false);
    final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: nav, home: const Scaffold(body: Text('home'))),
    );

    final AppPageRoute<void> route =
        appPageRoute<void>((_) => const Scaffold(body: Text('next')));
    // مدة الانتقال نفسها صفر، مش 200ms.
    expect(route.transitionDuration, Duration.zero);
    expect(route.reverseTransitionDuration, Duration.zero);

    nav.currentState!.push(route);
    await tester.pump();

    expect(find.text('next'), findsOneWidget);
    final SlideTransition slide = tester.widget<SlideTransition>(
      find
          .ancestor(of: find.text('next'), matching: find.byType(SlideTransition))
          .first,
    );
    expect(slide.position.value, Offset.zero);
    final FadeTransition fade = tester.widget<FadeTransition>(
      find
          .ancestor(of: find.text('next'), matching: find.byType(FadeTransition))
          .first,
    );
    expect(fade.opacity.value, 1.0);
  });

  testWidgets('الشيت والحوار بيفتحوا في صفر وقت والحركة مقفولة',
      (WidgetTester tester) async {
    setMotionEnabled(false);
    final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
    // الثيم الحقيقي مهم هنا: showAppSheet/showAppDialog بيقروا المدة من
    // context.motion اللي بييجي من ثيم التطبيق، مش من activeMotion مباشرة.
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      theme: AppTheme.light(),
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Column(
            children: <Widget>[
              TextButton(
                onPressed: () => showAppSheet<void>(
                  context: context,
                  builder: (_) => const Text('sheet'),
                ),
                child: const Text('open-sheet'),
              ),
              TextButton(
                onPressed: () => showAppDialog<void>(
                  context: context,
                  builder: (_) => const Text('dialog'),
                ),
                child: const Text('open-dialog'),
              ),
            ],
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open-sheet'));
    await tester.pump();
    expect(find.text('sheet'), findsOneWidget);
    // الشيت ظهر في مكانه النهائي من أول فريم: مكانه ما بيتغيرش بعد الاستقرار.
    final Offset sheetAtFirstFrame = tester.getTopLeft(find.text('sheet'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('sheet')), sheetAtFirstFrame);

    // الحوار: بنفتحه من سياق الـnavigator مباشرة (نفس الثيم).
    showAppDialog<void>(
      context: nav.currentState!.context,
      builder: (_) => const Text('dialog'),
    );
    await tester.pump();
    expect(find.text('dialog'), findsOneWidget);
    // الحوار كذلك: مكانه النهائي من أول فريم.
    final Offset dialogAtFirstFrame = tester.getTopLeft(find.text('dialog'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('dialog')), dialogAtFirstFrame);
  });

  testWidgets('PulseDot بيقف خالص والحركة مقفولة', (WidgetTester tester) async {
    setMotionEnabled(false);
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: PulseDot(child: SizedBox(width: 8, height: 8))),
      ),
    );
    // مفيش FadeTransition جوه النقطة = مفيش نبض ومفيش فريمات بتتطلب.
    expect(
      find.descendant(
        of: find.byType(PulseDot),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  test('مهل العرض مش بتتصفّر مع تقليل الحركة', () {
    setMotionEnabled(false);
    // دي مهل عرض مش حركة: بتفضل زي ما هي مهما كان المفتاح.
    expect(AppTiming.base.storyText, const Duration(seconds: 5));
    expect(AppTiming.base.storyImage, const Duration(seconds: 7));
    expect(AppTiming.base.highlightHold, const Duration(milliseconds: 600));
    expect(AppTiming.base.toastHold, const Duration(milliseconds: 2500));
    expect(AppTiming.base.stripHold, const Duration(milliseconds: 2500));
    expect(AppTiming.base.settleHold, const Duration(milliseconds: 900));
    expect(AppTiming.base.holds.every((Duration d) => d > Duration.zero), isTrue);
  });
}
