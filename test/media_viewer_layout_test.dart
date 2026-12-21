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

void main() {
  testWidgets('golden: viewer frame', (WidgetTester tester) async {
    await pumpAt(tester, const Size(800, 600));
    await expectLater(
      find.byType(MediaViewer),
      matchesGoldenFile('goldens/viewer_frame.png'),
    );
  });

  testWidgets('viewer frame at 1600x813', (WidgetTester tester) async {
    await pumpAt(tester, const Size(1600, 813));
    final name = rectOf(tester, find.text('أنت'));
    final counter = rectOf(tester, find.text('٣ من ٣'));
    final save = rectOf(tester, find.text('حفظ على الجهاز'));
    // إطار الصورة نفسه (الحاوية اللي جوه الشريطين) — الصورة بتتقاس جوّاه.
    final img = rectOf(
      tester,
      find
          .descendant(of: find.byType(InteractiveViewer), matching: find.byType(Center))
          .first,
    );
    final bottomBar = rectOf(
      tester,
      find.ancestor(of: find.text('حفظ على الجهاز'), matching: find.byType(Container)).first,
    );
    // ignore: avoid_print
    print('FRAME name=$name counter=$counter save=$save image=$img bottomBar=$bottomBar');
    expect(name, isNotNull);
    expect(name!.top, greaterThanOrEqualTo(4), reason: 'اسم المرسل ملزوق في حد الشاشة');
    expect(counter!.top, greaterThanOrEqualTo(4));
    expect(img, isNotNull);
    expect(img!.height, greaterThan(0));
    if (bottomBar != null) {
      expect(img.bottom, lessThanOrEqualTo(bottomBar.top + 0.5),
          reason: 'الصورة داخلة تحت الشريط السفلي');
    }
    expect(img.top, greaterThanOrEqualTo(56), reason: 'الصورة داخلة تحت الشريط العلوي');
  });

  testWidgets('viewer frame at 400x800', (WidgetTester tester) async {
    await pumpAt(tester, const Size(400, 800));
    final name = rectOf(tester, find.text('أنت'));
    // إطار الصورة نفسه (الحاوية اللي جوه الشريطين) — الصورة بتتقاس جوّاه.
    final img = rectOf(
      tester,
      find
          .descendant(of: find.byType(InteractiveViewer), matching: find.byType(Center))
          .first,
    );
    // ignore: avoid_print
    print('FRAME400 name=$name image=$img');
    expect(name!.top, greaterThanOrEqualTo(4));
    expect(img!.top, greaterThanOrEqualTo(56));
  });

  testWidgets('viewer frame with large text at 1600x813', (WidgetTester tester) async {
    await pumpAt(tester, const Size(1600, 813), scale: 1.6);
    final name = rectOf(tester, find.text('أنت'));
    final counter = rectOf(tester, find.text('٣ من ٣'));
    // ignore: avoid_print
    print('FRAME_SCALE name=$name counter=$counter');
    expect(name!.top, greaterThanOrEqualTo(4));
    expect(counter!.top, greaterThanOrEqualTo(4));
  });
}

// golden: بندقق بعيننا إن الصورة جوّه الإطار مش على حد الشاشة
