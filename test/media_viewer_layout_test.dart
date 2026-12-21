import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_viewer.dart';

Future<void> pumpAt(WidgetTester tester, Size size, {double scale = 1.0}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final items = <MediaViewerItem>[
    const MediaViewerItem(path: 'a', senderName: 'أنت'),
    const MediaViewerItem(path: 'b', senderName: 'أنت'),
    const MediaViewerItem(path: 'c', senderName: 'أنت'),
  ];
  await tester.runAsync(() async {
    await tester.pumpWidget(MaterialApp(
      home: MediaViewer(
        items: items,
        initialIndex: 2,
        resolveFile: (String p) async => File('/tmp/app/testdata/tall.png'),
      ),
    ));
    // فك ترميز الصورة حقيقي في الاختبار: من غير runAsync مفيش بايتات بتتفك.
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Rect? rectOf(WidgetTester tester, Finder f) {
  final els = f.evaluate().toList();
  if (els.isEmpty) return null;
  final box = els.first.renderObject as RenderBox?;
  if (box == null || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

Finder get imageArea => find
    .descendant(of: find.byType(InteractiveViewer), matching: find.byType(Center))
    .first;

void main() {
  testWidgets('viewer frame at 1600x813', (WidgetTester tester) async {
    await pumpAt(tester, const Size(1600, 813));
    final name = rectOf(tester, find.text('أنت'));
    final counter = rectOf(tester, find.text('٣ من ٣'));
    final area = rectOf(tester, imageArea);
    final bottomBar = rectOf(
      tester,
      find
          .ancestor(of: find.text('حفظ على الجهاز'), matching: find.byType(Container))
          .first,
    );
    // ignore: avoid_print
    print('FRAME name=$name counter=$counter area=$area bottomBar=$bottomBar');
    expect(name!.top, greaterThanOrEqualTo(4),
        reason: 'اسم المرسل ملزوق في حد الشاشة');
    expect(counter!.top, greaterThanOrEqualTo(4));
    expect(area!.top, greaterThanOrEqualTo(56),
        reason: 'الصورة داخلة تحت الشريط العلوي');
    if (bottomBar != null) {
      expect(area.bottom, lessThanOrEqualTo(bottomBar.top + 0.5),
          reason: 'الصورة داخلة تحت الشريط السفلي');
    }
  });

  testWidgets('viewer frame at 400x800', (WidgetTester tester) async {
    await pumpAt(tester, const Size(400, 800));
    final name = rectOf(tester, find.text('أنت'));
    final area = rectOf(tester, imageArea);
    // ignore: avoid_print
    print('FRAME400 name=$name area=$area');
    expect(name!.top, greaterThanOrEqualTo(4));
    expect(area!.top, greaterThanOrEqualTo(56));
  });

  testWidgets('viewer frame with large text', (WidgetTester tester) async {
    await pumpAt(tester, const Size(1600, 813), scale: 1.6);
    final name = rectOf(tester, find.text('أنت'));
    final counter = rectOf(tester, find.text('٣ من ٣'));
    // ignore: avoid_print
    print('FRAME_SCALE name=$name counter=$counter');
    expect(name!.top, greaterThanOrEqualTo(4));
    expect(counter!.top, greaterThanOrEqualTo(4));
  });

  testWidgets('thumb shows while the full image still loads',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final never = Completer<File?>();
    await tester.pumpWidget(MaterialApp(
      home: MediaViewer(
        items: const <MediaViewerItem>[
          MediaViewerItem(path: 'full', thumbPath: 'thumb', senderName: 'أنت'),
        ],
        resolveFile: (String p) async =>
            p == 'thumb' ? File('/tmp/app/testdata/tall.png') : never.future,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // ignore: avoid_print
    print('THUMB images=${find.byType(Image).evaluate().length} '
        'spinners=${find.byType(CircularProgressIndicator).evaluate().length}');
    expect(find.byType(Image), findsOneWidget,
        reason: 'المصغّرة لازم تبان فورًا');
    expect(find.byType(CircularProgressIndicator), findsOneWidget,
        reason: 'السبينر بتاع الصورة الكبيرة');
  });

  testWidgets('no thumb = same old behaviour', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final never = Completer<File?>();
    await tester.pumpWidget(MaterialApp(
      home: MediaViewer(
        items: const <MediaViewerItem>[
          MediaViewerItem(path: 'full', senderName: 'أنت'),
        ],
        resolveFile: (String p) async => never.future,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // ignore: avoid_print
    print('NOTHUMB images=${find.byType(Image).evaluate().length} '
        'spinners=${find.byType(CircularProgressIndicator).evaluate().length}');
    expect(find.byType(Image), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
