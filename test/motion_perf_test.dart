import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_motion.dart';
import 'package:messenger/theme/app_theme.dart';

/// قياس الحركة ولقطاتها: نفس الشجرة، نفس التوكنز.
///
/// بيتشغل مرتين: على الفرع الجديد وعلى الأساس، عشان الأرقام تتقارن.
///   flutter test test/motion_perf_test.dart
/// وللقطات:
///   flutter test test/motion_perf_test.dart --update-goldens

Future<void> _loadFonts() async {
  final loader = FontLoader('Cairo');
  for (final name in <String>[
    'Cairo-Regular.ttf',
    'Cairo-Medium.ttf',
    'Cairo-SemiBold.ttf',
    'Cairo-Bold.ttf',
  ]) {
    final file = File('assets/fonts/cairo/$name');
    if (!file.existsSync()) continue;
    loader.addFont(Future<ByteData>.value(
      ByteData.sublistView(file.readAsBytesSync()),
    ));
  }
  await loader.load();
}

Widget _app({required Widget home}) => MaterialApp(
      theme: AppTheme.light(),
      debugShowCheckedModeBanner: false,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

Widget _home({VoidCallback? onPush}) => Scaffold(
      appBar: AppBar(title: const Text('المحادثات')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            for (var i = 0; i < 8; i++)
              ListTile(
                leading: const CircleAvatar(child: Text('س')),
                title: Text('محادثة $i'),
                subtitle: const Text('آخر رسالة في المحادثة دي'),
              ),
            TextButton(
              onPressed: onPush,
              child: const Text('افتح'),
            ),
          ],
        ),
      ),
    );

const Widget _second = Scaffold(
  appBar: null,
  body: Center(child: Text('شاشة المحادثة')),
);

void main() {
  setUpAll(() async {
    await _loadFonts();
  });

  testWidgets('قياس فريمات فتح الصفحة', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app(home: _home()));
    await tester.pumpAndSettle();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    final times = <double>[];
    navigator.push(appPageRoute<void>((_) => _second));
    // 200ms عند 60fps = 12 إطار تقريبًا.
    for (var i = 0; i < 13; i++) {
      final watch = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 16));
      watch.stop();
      times.add(watch.elapsedMicroseconds / 1000);
    }
    await tester.pumpAndSettle();
    _report('فتح صفحة', times);
  });

  testWidgets('قياس فريمات الشيت', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late BuildContext ctx;
    await tester.pumpWidget(_app(
      home: Builder(builder: (context) {
        ctx = context;
        return _home();
      }),
    ));
    await tester.pumpAndSettle();

    final times = <double>[];
    showAppSheet<void>(
      context: ctx,
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < 6; i++) ListTile(title: Text('خيار $i')),
        ],
      ),
    );
    for (var i = 0; i < 13; i++) {
      final watch = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 16));
      watch.stop();
      times.add(watch.elapsedMicroseconds / 1000);
    }
    await tester.pumpAndSettle();
    _report('فتح شيت', times);
  });

  testWidgets('لقطات الحركة', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app(home: _home()));
    await tester.pumpAndSettle();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    // ٧ لقطات على 200ms.
    navigator.push(appPageRoute<void>((_) => _second));
    for (var i = 0; i < 7; i++) {
      await tester.pump(Duration(milliseconds: i == 0 ? 1 : 33));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/motion_push_${i.toString().padLeft(2, '0')}.png'),
      );
    }
    await tester.pumpAndSettle();

    // قايمة الضغط المطول (شيت بيتكبر).
    late BuildContext ctx;
    await tester.pumpWidget(_app(
      home: Builder(builder: (context) {
        ctx = context;
        return _home();
      }),
    ));
    await tester.pumpAndSettle();
    showAppSheet<void>(
      context: ctx,
      scaleFrom: 0.96,
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < 6; i++) ListTile(title: Text('خيار $i')),
        ],
      ),
    );
    for (var i = 0; i < 7; i++) {
      await tester.pump(Duration(milliseconds: i == 0 ? 1 : 33));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/motion_sheet_${i.toString().padLeft(2, '0')}.png'),
      );
    }
    await tester.pumpAndSettle();

    // حوار.
    showAppDialog<void>(
      context: ctx,
      builder: (_) => const AlertDialog(
        title: Text('تحذف الرسالة؟'),
        content: Text('مش هترجع تاني'),
      ),
    );
    for (var i = 0; i < 7; i++) {
      await tester.pump(Duration(milliseconds: i == 0 ? 1 : 33));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/motion_dialog_${i.toString().padLeft(2, '0')}.png'),
      );
    }
    await tester.pumpAndSettle();
  });
}

void _report(String label, List<double> times) {
  final worst = times.reduce((a, b) => a > b ? a : b);
  final total = times.fold<double>(0, (a, b) => a + b);
  // ignore: avoid_print
  print('[motion] $label: frames=${times.length} '
      'avg=${(total / times.length).toStringAsFixed(2)}ms '
      'worst=${worst.toStringAsFixed(2)}ms');
}
