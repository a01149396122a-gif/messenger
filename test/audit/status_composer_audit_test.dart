// تدقيق أزرار شاشة كتابة الحالة — ١٣ عنصر طلعوا NO-EFFECT في مسح الشاشات.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_status_repository.dart';

class _Obs extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previous) => pushes++;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 300));
}

void _line(String item, String token, String detail) {
  // ignore: avoid_print
  print('ST|$item|$token|$detail');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('كل عنصر في شاشة الحالة', (tester) async {
    final obs = _Obs();
    final repo = FakeStatusRepository();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      navigatorObservers: <NavigatorObserver>[obs],
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: StatusComposerScreen(repository: repo),
    ));
    await _settle(tester);

    // كل العناصر القابلة للمس الظاهرة.
    final tappables = find.byWidgetPredicate((w) {
      if (w is IconButton) return true;
      if (w is InkWell) return true;
      if (w is GestureDetector) return true;
      if (w is TextButton) return true;
      if (w is ElevatedButton) return true;
      if (w is FilledButton) return true;
      return false;
    });
    final count = tappables.evaluate().length;
    // ignore: avoid_print
    print('ST|(العدد)|COUNT|$count');
    for (var i = 0; i < count; i++) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        navigatorObservers: <NavigatorObserver>[obs],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusComposerScreen(repository: FakeStatusRepository()),
      ));
      await _settle(tester);
      final els = tappables.evaluate().toList();
      if (i >= els.length) break;
      final el = els[i];
      // الوصف: tooltip أو نص جوه العنصر.
      String label = '?';
      final w = el.widget;
      if (w is IconButton && w.tooltip != null) label = w.tooltip!;
      if (label == '?') {
        final parts = <String>[];
        void walk(Element e) {
          final c = e.widget;
          if (c is Text && (c.data ?? '').isNotEmpty) parts.add(c.data!);
          if (c is Icon) parts.add(c.icon?.codePoint.toString() ?? '');
          e.visitChildElements(walk);
        }

        walk(el);
        if (parts.isNotEmpty) label = parts.take(3).join('/');
      }
      final textsBefore = _texts();
      final pushesBefore = obs.pushes;
      String detail = '';
      try {
        await tester.tap(find.byWidgetPredicate((x) => identical(x, el.widget))
            .first, warnIfMissed: false);
        await _settle(tester);
      } catch (e) {
        _line('$i $label', 'THROW', e.runtimeType.toString());
        continue;
      }
      final late = tester.takeException();
      if (late != null) {
        _line('$i $label', 'THROW', late.runtimeType.toString());
        continue;
      }
      final textsAfter = _texts();
      final changed = textsBefore != textsAfter || pushesBefore != obs.pushes;
      if (changed) detail = 'pushes:${obs.pushes - pushesBefore}';
      _line('$i $label', changed ? 'EFFECT' : 'NO-EFFECT', detail);
    }
  });

  _publishChecks();
}

String _texts() {
  final out = <String>[];
  for (final e in find.byType(Text).evaluate()) {
    final d = (e.widget as Text).data;
    if (d != null && d.trim().isNotEmpty) out.add(d.trim());
  }
  out.sort();
  return out.join('~');
}

// فحص موجّه: «نشر» مقفول وهو فاضي، وبيشتغل أول ما يتكتب نص؟
void _publishChecks() {
  testWidgets('نشر: مقفول فاضي وبيشتغل بنص', (tester) async {
    final repo = FakeStatusRepository();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: StatusComposerScreen(repository: repo),
    ));
    await _settle(tester);
    final before = find.text('نشر');
    // ignore: avoid_print
    print('ST|نشر-قبل|COUNT|${before.evaluate().length}');
    for (final e in before.evaluate()) {
      final w = e.widget;
      if (w is Text) {
        // ignore: avoid_print
        print('ST|نشر-قبل|STYLE|${w.style?.color}');
      }
    }
    await tester.enterText(find.byType(TextField).first, 'حالة تجريبية');
    await _settle(tester);
    await tester.pumpAndSettle();
    final after = find.text('نشر');
    for (final e in after.evaluate()) {
      final w = e.widget;
      if (w is Text) {
        // ignore: avoid_print
        print('ST|نشر-بعد|STYLE|${w.style?.color}');
      }
    }
    final callsBefore = repo.publishedText.length;
    await tester.tap(find.text('نشر').last, warnIfMissed: false);
    await _settle(tester);
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('ST|نشر-بعد-الدوس|PUBLISHED|${repo.publishedText.length - callsBefore}');
  });
}
