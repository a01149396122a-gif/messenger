import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';

/// الحفظ والمشاركة من عارض الصور.
///
/// العارض بياخد مسار التخزين (`<uid>/<file>`) مش مسار ملف على الجهاز،
/// فالحفظ والمشاركة لازم يشتغلوا على الملف المحلي اللي بيرجّعه `resolveFile`
/// — قبل كده كانوا بيبعتوا مسار التخزين الخام لقناة النظام فمفيش حاجة
/// بتتحفظ ولا بتتشترك.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 1×1 PNG صحيحة: فك الترميز بينجح فمفيش استثناء صورة في الاختبار.
  final List<int> png = <int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41,
    0x54, 0x78, 0xDA, 0x63, 0xFC, 0xCF, 0xC0, 0x50,
    0x0F, 0x00, 0x04, 0x85, 0x01, 0x80, 0x84, 0xA9,
    0x8C, 0x21, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45,
    0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ];

  late Directory dir;
  late File file;
  late List<String> resolved;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('viewer_share');
    file = File('${dir.path}/photo.png')..writeAsBytesSync(png);
    resolved = <String>[];
  });

  Future<void> pump(
    WidgetTester tester, {
    Future<bool> Function(File file, String name)? onSave,
    Future<bool> Function(File file, String name)? onShare,
  }) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: MediaViewer(
        items: const <MediaViewerItem>[
          MediaViewerItem(path: 'uid-1/photo.png', senderName: 'سارة'),
        ],
        resolveFile: (String path) async {
          resolved.add(path);
          return file;
        },
        onSave: onSave,
        onShare: onShare,
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('الحفظ بياخد الملف المحلي مش مسار التخزين', (tester) async {
    File? saved;
    String? savedName;
    await pump(tester, onSave: (File f, String name) async {
      saved = f;
      savedName = name;
      return true;
    });

    await tester.tap(find.byTooltip('تحميل'));
    await tester.pumpAndSettle();

    expect(resolved, <String>['uid-1/photo.png'],
        reason: 'لازم يحوّل مسار التخزين لملف محلي');
    expect(saved?.path, file.path);
    expect(savedName, 'photo.png');
  });

  testWidgets('المشاركة بتاخد نفس الملف واسمه', (tester) async {
    File? shared;
    String? sharedName;
    await pump(tester, onShare: (File f, String name) async {
      shared = f;
      sharedName = name;
      return true;
    });

    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مشاركة'));
    await tester.pumpAndSettle();

    expect(shared?.path, file.path);
    expect(sharedName, 'photo.png');
  });

  testWidgets('فشل الحفظ بيقول للمستخدم، مش بيسكت', (tester) async {
    await pump(tester, onSave: (File f, String name) async => false);

    await tester.tap(find.byTooltip('تحميل'));
    await tester.pumpAndSettle();

    expect(find.text('مش قادر أحفظ الصورة في المعرض'), findsOneWidget);
  });

  testWidgets('فشل المشاركة بيقول للمستخدم', (tester) async {
    await pump(tester, onShare: (File f, String name) async => false);

    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مشاركة'));
    await tester.pumpAndSettle();

    expect(find.text('مش قادر أشارك الصورة'), findsOneWidget);
  });

  testWidgets('ملف مش موجود = أيقونة مكسورة بدل شاشة فاضية', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: MediaViewer(
        items: const <MediaViewerItem>[
          MediaViewerItem(path: 'uid-1/missing.png', senderName: 'سارة'),
        ],
        resolveFile: (String path) async => null,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('الملف بيتحلّ مرة واحدة مهما ضغطت حفظ ومشاركة', (tester) async {
    await pump(
      tester,
      onSave: (File f, String name) async => true,
      onShare: (File f, String name) async => true,
    );

    await tester.tap(find.byTooltip('تحميل'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مشاركة'));
    await tester.pumpAndSettle();

    expect(resolved, <String>['uid-1/photo.png'],
        reason: 'مفيش تنزيل تاني لنفس الصورة');
  });
}
