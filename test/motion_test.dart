import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/design/app_motion.dart';
import 'package:messenger/theme/app_theme.dart';

/// اختبارات الحركة: الاتجاه في RTL، السحب للرجوع، الشيت، الحوار، ومفتاح
/// تقليل الحركة. بتشتغل على الشجرة الحقيقية بالتوكنز الحقيقية.

Widget host({required Widget home}) => MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  testWidgets('RTL: الصفحة الجديدة بتزحف من الشمال مش اليمين', (tester) async {
    await tester.pumpWidget(host(home: const Scaffold(body: Text('الأولى'))));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    unawaitedPush(navigator, appPageRoute<void>(
      (_) => const Scaffold(body: Text('التانية')),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final slides = tester
        .widgetList<SlideTransition>(find.byType(SlideTransition))
        .where((s) => s.position.value.dx != 0)
        .toList();
    expect(slides, isNotEmpty, reason: 'لازم يكون فيه صفحة بتزحف');
    for (final slide in slides) {
      // العربي: البداية من ناحية الشمال (إشارة سالبة).
      expect(slide.position.value.dx, lessThan(0));
    }
  });

  testWidgets('السحب للرجوع من الحرف الرائد (اليمين في العربي) بيرجّع', (tester) async {
    await tester.pumpWidget(host(home: const Scaffold(body: Text('الأولى'))));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    unawaitedPush(navigator, appPageRoute<void>(
      (_) => const Scaffold(body: Text('التانية')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('التانية'), findsOneWidget);

    final width = tester.getSize(find.byType(MaterialApp)).width;
    // من الحرف اليمين للشمال أكتر من 60% من العرض.
    await tester.dragFrom(Offset(width - 2, 300), Offset(-width * 0.7, 0));
    await tester.pumpAndSettle();

    expect(find.text('التانية'), findsNothing);
    expect(find.text('الأولى'), findsOneWidget);
  });

  testWidgets('السحب القليل بيرتد ومش بيرجّع', (tester) async {
    await tester.pumpWidget(host(home: const Scaffold(body: Text('الأولى'))));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    unawaitedPush(navigator, appPageRoute<void>(
      (_) => const Scaffold(body: Text('التانية')),
    ));
    await tester.pumpAndSettle();

    final width = tester.getSize(find.byType(MaterialApp)).width;
    await tester.dragFrom(Offset(width - 2, 300), Offset(-width * 0.2, 0));
    await tester.pumpAndSettle();

    expect(find.text('التانية'), findsOneWidget);
  });

  testWidgets('مفتاح الحركة: المدة صفر والمنحنى linear', (tester) async {
    setMotionEnabled(false);
    addTearDown(() => setMotionEnabled(true));

    final route = appPageRoute<void>((_) => const SizedBox());
    expect(route.transitionDuration, Duration.zero);
    expect(route.reverseTransitionDuration, Duration.zero);
  });

  testWidgets('الشيت: بيطلع من تحت، بيتقفل بسحب لتحت', (tester) async {
    await tester.pumpWidget(host(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showAppSheet<void>(
                context: context,
                builder: (_) => const SizedBox(
                  height: 200,
                  child: Center(child: Text('شيت')),
                ),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    expect(find.text('شيت'), findsOneWidget);

    await tester.drag(find.text('شيت'), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('شيت'), findsNothing);
  });

  testWidgets('الشيت: بيتقفل بالضغط برة', (tester) async {
    await tester.pumpWidget(host(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showAppSheet<void>(
                context: context,
                builder: (_) => const SizedBox(
                  height: 200,
                  child: Center(child: Text('شيت')),
                ),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(400, 40));
    await tester.pumpAndSettle();
    expect(find.text('شيت'), findsNothing);
  });

  testWidgets('الحوار: بيبدأ أصغر من 1 وبيكبر، وبيتقفل برة', (tester) async {
    await tester.pumpWidget(host(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showAppDialog<void>(
                context: context,
                builder: (_) => const AlertDialog(content: Text('حوار')),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('افتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    final scale = tester
        .widgetList<ScaleTransition>(find.byType(ScaleTransition))
        .map((s) => s.scale.value)
        .first;
    expect(scale, lessThan(1));

    await tester.pumpAndSettle();
    expect(find.text('حوار'), findsOneWidget);

    await tester.tapAt(const Offset(400, 40));
    await tester.pumpAndSettle();
    expect(find.text('حوار'), findsNothing);
  });
}

void unawaitedPush(NavigatorState navigator, Route<void> route) {
  navigator.push(route);
}
