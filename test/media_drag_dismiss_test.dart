import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';

/// صف ٣١: السحب الرأسي بيقفل عارض الميديا.
/// العتبة Space.u120 = 120، والسحب البسيط بيرجع الصورة مكانها.

/// العارض بيعرض سبينر متحرك لحد ٢٠ ثانية زمن حقيقي (`_waiting` في
/// `media_viewer.dart`)، فـ`pumpAndSettle` مابيسكنش أبدًا. بنقدّم الزمن
/// بخطوة محدودة بدل ما نستنى سكون مش هيحصل.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('viewer_drag');
  });

  Future<void> pumpHost(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final items = <MediaViewerItem>[
      for (var i = 0; i < 3; i++)
        MediaViewerItem(path: '${dir.path}/p$i.jpg', senderName: 'سارة'),
    ];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                PageRouteBuilder<void>(
                  opaque: false,
                  barrierColor: Colors.transparent,
                  pageBuilder: (_, __, ___) => MediaViewer(items: items),
                ),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await _settle(tester);
    expect(find.byType(MediaViewer), findsOneWidget);
  }

  testWidgets('سحب لتحت أكتر من العتبة بيقفل العارض', (tester) async {
    await pumpHost(tester);
    await tester.drag(find.byType(MediaViewer), const Offset(0, 300));
    await _settle(tester);
    expect(find.byType(MediaViewer), findsNothing);
    expect(find.text('افتح'), findsOneWidget);
  });

  testWidgets('سحب لفوق أكتر من العتبة بيقفل كمان', (tester) async {
    await pumpHost(tester);
    await tester.drag(find.byType(MediaViewer), const Offset(0, -300));
    await _settle(tester);
    expect(find.byType(MediaViewer), findsNothing);
  });

  testWidgets('سحب صغير بيرجع الصورة مكانها والعارض بيفضل', (tester) async {
    await pumpHost(tester);
    await tester.drag(find.byType(MediaViewer), const Offset(0, 40));
    await _settle(tester);
    expect(find.byType(MediaViewer), findsOneWidget);
    // رجع لمكانه: مفيش إزاحة متبقية على الترانسفورم.
    final moved = tester
        .widgetList<Transform>(find.byType(Transform))
        .where((t) => t.transform.getTranslation().y.abs() > 0.5);
    expect(moved, isEmpty);
  });

  testWidgets('السحب مش بيمنع التنقّل الأفقي بين الصور', (tester) async {
    await pumpHost(tester);
    expect(find.text('١ من ٣'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await _settle(tester);
    expect(find.byType(MediaViewer), findsOneWidget);
    expect(find.text('٢ من ٣'), findsOneWidget);
  });
}
