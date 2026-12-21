import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';

/// عارض الصور: عدّاد + اسم المرسل + تكبير 1↔4 + دبل تاب 1↔2.5.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('viewer');
  });

  Future<void> pump(WidgetTester tester, int count, {int initial = 0}) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final items = <MediaViewerItem>[
      for (var i = 0; i < count; i++)
        MediaViewerItem(
          path: '${dir.path}/p$i.jpg',
          senderName: i == 0 ? 'سارة' : 'عمر',
        ),
    ];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: MediaViewer(items: items, initialIndex: initial),
    ));
    await tester.pump();
  }

  testWidgets('العداد واسم المرسل بيظهروا', (tester) async {
    await pump(tester, 5, initial: 1);
    expect(find.text('2 من 5'), findsOneWidget);
    expect(find.text('عمر'), findsOneWidget);
    expect(find.text('حفظ على الجهاز'), findsOneWidget);
    expect(find.text('مشاركة'), findsOneWidget);
  });

  // العداد في واجهة عربية بيتقري من اليمين للشمال: «8 / 9» كان بيبان
  // «9 / 8» والناس فكراه «9 من 8». كلمة «من» بتشيل اللبس خالص.
  testWidgets('العداد بيستخدم «من» مش الشرطة، والترتيب صح', (tester) async {
    await pump(tester, 9, initial: 7);
    expect(find.text('8 من 9'), findsOneWidget);
    expect(find.textContaining(' / '), findsNothing);
    expect(find.text('9 من 8'), findsNothing);
  });

  testWidgets('صورة واحدة: مفيش عدّاد', (tester) async {
    await pump(tester, 1);
    expect(find.text('1 من 1'), findsNothing);
    expect(find.text('سارة'), findsOneWidget);
  });

  testWidgets('دبل تاب بيكبّر لـ2.5 وبعدين يرجّع لـ1', (tester) async {
    await pump(tester, 3);
    final viewer = find.byType(InteractiveViewer).first;

    await tester.tap(viewer);
    await tester.pump(const Duration(milliseconds: 10)); // design-lint: ok
    await tester.tap(viewer);
    await tester.pumpAndSettle();

    var scale = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!
        .value
        .getMaxScaleOnAxis();
    expect(scale, closeTo(2.5, 0.01));

    await tester.tap(viewer);
    await tester.pump(const Duration(milliseconds: 10)); // design-lint: ok
    await tester.tap(viewer);
    await tester.pumpAndSettle();

    scale = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!
        .value
        .getMaxScaleOnAxis();
    expect(scale, closeTo(1.0, 0.01));
  });

  testWidgets('العداد ما يعديش عدد الصور', (tester) async {
    // initialIndex أكبر من المدى: لازم يظهر «8 من 8» مش «9 من 8».
    await pump(tester, 8, initial: 8);
    expect(find.text('9 من 8'), findsNothing);
    expect(find.text('8 من 8'), findsOneWidget);
  });

  testWidgets('العداد ما يعديش المدى لو القايمة قصرت والعارض اتبنى تاني',
      (tester) async {
    // اللي بيحصل في التطبيق: العارض بيتبني تاني بقايمة صور أقصر، والـindex
    // القديم بيفضل زي ما هو — العدّاد كان بيطلع «9 من 5».
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    List<MediaViewerItem> items(int count) => <MediaViewerItem>[
          for (var i = 0; i < count; i++)
            MediaViewerItem(path: '${dir.path}/q$i.jpg', senderName: 'عمر'),
        ];

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: MediaViewer(items: items(9), initialIndex: 8),
    ));
    await tester.pump();
    expect(find.text('9 من 9'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: MediaViewer(items: items(5), initialIndex: 8),
    ));
    await tester.pump();
    expect(find.text('9 من 5'), findsNothing);
    expect(find.text('5 من 5'), findsOneWidget);
  });

  testWidgets('السحب على الصورة بيتقفل عند 1.0 ويفتح بعد التكبير', (tester) async {
    await pump(tester, 3);
    InteractiveViewer viewer() => tester.widget<InteractiveViewer>(
          find.byType(InteractiveViewer).first,
        );
    expect(viewer().panEnabled, isFalse,
        reason: 'عند 1.0 السحب لازم يروح للـPageView');

    // دبل تاب ⇒ تكبير ⇒ السحب جوه الصورة.
    final target = find.byType(InteractiveViewer).first;
    await tester.tap(target);
    await tester.pump(const Duration(milliseconds: 10)); // design-lint: ok
    await tester.tap(target);
    await tester.pumpAndSettle();

    expect(viewer().panEnabled, isTrue,
        reason: 'بعد التكبير السحب لازم يتحكم في الصورة');
  });

  testWidgets('حدود التكبير 1..4', (tester) async {
    await pump(tester, 2);
    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer).first,
    );
    expect(viewer.minScale, 1);
    expect(viewer.maxScale, 4);
  });
}
