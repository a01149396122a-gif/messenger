// سلوك التكبير في عارض الميديا: واتساب بيكبّر الصورة بضغطتين صباع
// (pinch) وبيرجّعها. التست ده بيقيس التكبير الفعلي على شجرة الـwidgets
// مش على صورة — الأنيميشن مش محتاج لقطة.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';

Future<void> _openViewer(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: MediaViewer(
      items: const <MediaViewerItem>[
        MediaViewerItem(path: '/tmp/shot.jpg', senderName: 'نور حسن'),
      ],
      chatTitle: 'سارة',
      resolveFile: (String p) async => File(p),
    ),
  ));
  for (int i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
  }
  await tester.pump(const Duration(milliseconds: 200));
}

double _maxScale(WidgetTester tester) {
  final Iterable<Transform> transforms = tester.widgetList<Transform>(
    find.descendant(
        of: find.byType(InteractiveViewer), matching: find.byType(Transform)),
  );
  // ignore: avoid_print
  print('TRANSFORMS count=${transforms.length}');
  if (transforms.isEmpty) return 1;
  return transforms
      .map((Transform t) => t.transform.getMaxScaleOnAxis())
      .reduce(math.max);
}

void main() {
  testWidgets('الضغط بإصبعين بيكبّر الصورة فعلًا', (WidgetTester tester) async {
    await _openViewer(tester);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    final double before = _maxScale(tester);

    final Offset center = tester.getCenter(find.byType(InteractiveViewer));
    final TestGesture a =
        await tester.startGesture(center - const Offset(30, 0));
    final TestGesture b =
        await tester.startGesture(center + const Offset(30, 0));
    await tester.pump(const Duration(milliseconds: 30));
    for (int i = 0; i < 6; i++) {
      await a.moveBy(const Offset(-15, 0));
      await b.moveBy(const Offset(15, 0));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 300));

    final double after = _maxScale(tester);
    expect(after, greaterThan(before + 0.05),
        reason: 'الصورة ما كبرتش بالضغط بإصبعين ($before → $after)');
  });

  testWidgets('الضغط بإصبعين جوّه مش بيقفل العارض', (WidgetTester tester) async {
    await _openViewer(tester);
    final Offset center = tester.getCenter(find.byType(InteractiveViewer));
    final TestGesture a =
        await tester.startGesture(center - const Offset(30, 0));
    final TestGesture b =
        await tester.startGesture(center + const Offset(30, 0));
    await tester.pump(const Duration(milliseconds: 30));
    for (int i = 0; i < 4; i++) {
      await a.moveBy(const Offset(-10, 8));
      await b.moveBy(const Offset(10, 8));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MediaViewer), findsOneWidget,
        reason: 'التكبير قفل العارض');
  });
}
