// خمس إصلاحات الوسائط على release/197 — اختبار لكل بند.
//
// ١) عارض الفيديو لازم ياخد دالة اللينك الموقّع (الويب) — من غيرها كان
//    بيدّي المشغّل مسار تخزين خام ويفشل: «مش قادر أشغّل الفيديو ده».
// ٢) فقاعة الملف: أندرويد ١١+ محتاج <queries> بــVIEW وإلا الفتح بيرجع
//    false من غير أي رد فعل.
// ٣) «المعرض» لازم يقبل مستند (PDF) بدل «النوع ده مش مدعوم».
// ٤) معاينة الفيديو لازم تكون أول فريم مش أيقونة فيلم عامة.
// ٥) التحميل لازم يقول إنه نجح.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/features/chat/media_preview_screen.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';

/// أصغر JPEG صالح (١×١) — فريم فيديو وهمي للمعاينة.
final Uint8List _tinyJpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcU'
  'FhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgo'
  'KCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCAAIAAgDASIA'
  'AhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQA'
  'AAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3'
  'ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWm'
  'p6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEA'
  'AwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSEx'
  'BhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElK'
  'U1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3'
  'uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDKooor'
  '7k3P/9k=',
);

Widget _host(Widget home) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('five_fixes');
  });
  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  // ---------------------------------------------------------------- ١
  testWidgets('عارض الفيديو بياخد دالة اللينك الموقّع', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(MediaViewer(
      items: const <MediaViewerItem>[
        MediaViewerItem(path: 'chat/u1/clip.mp4'),
      ],
      resolveFile: (String path) async => null,
      resolveUrl: (String path) async => 'https://example.test/clip.mp4',
    )));
    await tester.pump();

    final Finder pane = find.byType(ViewerVideoPane);
    expect(pane, findsOneWidget);
    final ViewerVideoPane widget = tester.widget<ViewerVideoPane>(pane);
    expect(
      widget.resolveUrl,
      isNotNull,
      reason: 'الويب مفيش ملف محلي: المشغّل لازم لينك موقّع، '
          'وإلا مسار التخزين الخام بيروح لـnetworkUrl والتهيئة بترمي',
    );
    // نقفل الشاشة قبل ما ينتهي الاختبار عشان المؤقتات والسبينر يتنضفوا.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // ---------------------------------------------------------------- ٢
  test('المانيفست بيعرّف VIEW لمشاركة الروابط والملفات (أندرويد ١١+)', () {
    final String xml = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(xml.contains('android.intent.action.VIEW'), isTrue,
        reason: 'من غير VIEW الـlaunchUrl بيرجع false بصمت');
    expect(RegExp(r'<data\s+android:scheme="https"\s*/>').hasMatch(xml), isTrue);
    expect(RegExp(r'<data\s+android:scheme="content"\s*/>').hasMatch(xml), isTrue);
  });

  // ---------------------------------------------------------------- ٣
  test('مستند من «المعرض» بيمشي كملف مش UnsupportedMediaType', () async {
    final File pdf = File('${dir.path}/تقرير.pdf')
      ..writeAsBytesSync(<int>[0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E, 0x34]);
    final PickedMedia media =
        await MediaService.instance.documentFromGalleryXFile(XFile(pdf.path));
    expect(media.mime, 'application/pdf');
    expect(media.isImage, isFalse);
    expect(media.isVideo, isFalse);
    expect(media.name.endsWith('.pdf'), isTrue);
    expect(media.size, pdf.lengthSync());
  });

  test('ملف مش مدعوم من «المعرض» لسه بيترفض برسالة واضحة', () async {
    final File exe = File('${dir.path}/setup.exe')
      ..writeAsBytesSync(<int>[0x4D, 0x5A, 0x00, 0x02]);
    await expectLater(
      MediaService.instance.documentFromGalleryXFile(XFile(exe.path)),
      throwsA(isA<UnsupportedMediaType>()),
    );
  });

  // ---------------------------------------------------------------- ٤
  testWidgets('معاينة الفيديو بتعرض الفريم لو متاح', (tester) async {
    await tester.pumpWidget(_host(Scaffold(body: previewForVideo(bytes: _tinyJpeg))));
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.movie_outlined), findsNothing);
  });

  testWidgets('معاينة الفيديو بتفتح فورًا بالأيقونة وبعدها الفريم',
      (tester) async {
    await tester.pumpWidget(_host(Scaffold(
      body: VideoPreviewFrame(loader: () async => _tinyJpeg),
    )));
    // أول فريم: الشاشة موجودة ومفتوحة قبل ما الفريم يجهز.
    expect(find.byIcon(Icons.movie_outlined), findsOneWidget);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byType(Image), findsOneWidget, reason: 'الفريم حلّ محل الأيقونة');
    expect(find.byIcon(Icons.movie_outlined), findsNothing);
  });

  testWidgets('من غير فريم بترجع الأيقونة (ما تفشلش)', (tester) async {
    await tester.pumpWidget(_host(Scaffold(body: previewForVideo())));
    await tester.pump();
    expect(find.byIcon(Icons.movie_outlined), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  // ---------------------------------------------------------------- ٥
  testWidgets('التحميل بيقول إنه نجح', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final File img = File('${dir.path}/photo.jpg')..writeAsBytesSync(_tinyJpeg);
    await tester.pumpWidget(_host(MediaViewer(
      items: <MediaViewerItem>[MediaViewerItem(path: 'chat/u1/photo.jpg')],
      resolveFile: (String path) async => img,
      onSave: (File file, String fileName) async => true,
    )));
    await tester.pump();

    await tester.tap(find.byTooltip('تحميل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('اتحفظ في المعرض'), findsOneWidget,
        reason: 'قبل كده كان سبينر وبعده سكوت تام');
  });

  testWidgets('فشل التحميل بيقول السبب', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final File img = File('${dir.path}/photo2.jpg')..writeAsBytesSync(_tinyJpeg);
    await tester.pumpWidget(_host(MediaViewer(
      items: <MediaViewerItem>[MediaViewerItem(path: 'chat/u1/photo2.jpg')],
      resolveFile: (String path) async => img,
      onSave: (File file, String fileName) async => false,
    )));
    await tester.pump();

    await tester.tap(find.byTooltip('تحميل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('مش قادر أحفظ'), findsOneWidget);
  });
}
