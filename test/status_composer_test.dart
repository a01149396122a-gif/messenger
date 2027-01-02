import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_media.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  Future<void> pumpComposer(
    WidgetTester tester,
    FakeStatusRepository repository, {
    Future<StatusMediaBytes?> Function({bool video})? pickMedia,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusComposerScreen(
          repository: repository,
          pickMedia: pickMedia,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('زرار النشر مقفول والنص فاضي', (tester) async {
    final repository = FakeStatusRepository();
    await pumpComposer(tester, repository);

    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'نشر'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('نشر حالة نصية بيبعت النص واللون', (tester) async {
    final repository = FakeStatusRepository();
    await pumpComposer(tester, repository);

    await tester.enterText(find.byType(TextField), '  أول حالة  ');
    await tester.pump();
    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.publishedText, hasLength(1));
    expect(repository.publishedText.single['text'], '  أول حالة  ');
    expect(repository.publishedText.single['backgroundColor'], isA<int>());
  });

  testWidgets('اختيار لون تاني بيتغيّر معاه اللون المبعوت', (tester) async {
    final repository = FakeStatusRepository();
    await pumpComposer(tester, repository);

    await tester.enterText(find.byType(TextField), 'حالة');
    await tester.pump();
    // تالت لون في الشريط (index 2)
    await tester.tap(find.byKey(const ValueKey<String>('status-color-2')));
    await tester.pump();
    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // اللون الثالث في اللوحة الجديدة (#263238).
    expect(repository.publishedText.single['backgroundColor'], 0xFF263238);
  });

  testWidgets('صورة مع تعليق بتتنشر من غير نص', (tester) async {
    final repository = FakeStatusRepository();
    final media = StatusMediaBytes(
      // PNG 1×1 حقيقي — الصورة المعاينة بتتفك ترميز فعلًا في الاختبار.
      bytes: base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      ),
      name: 'صورة.png',
      mime: 'image/png',
    );

    await pumpComposer(tester, repository,
        pickMedia: ({bool video = false}) async => media);
    await tester.tap(find.byTooltip('إضافة صورة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // وضع الصورة: أزرار الاستبدال/الإزالة وحقل التعليق.
    expect(find.byTooltip('استبدال الملف'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'تعليق الصورة');
    await tester.pump();
    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.publishedImages, hasLength(1));
    expect(repository.publishedImages.single['caption'], 'تعليق الصورة');
    expect(repository.publishedImages.single['name'], 'صورة.png');
  });

  testWidgets('مدة الفيديو بتتقاس من الملف وبتتبعت مع النشر', (tester) async {
    final repository = FakeStatusRepository();
    // MP4 صغير: moov > mvhd (timescale 1000، مدة 3000ms).
    final mvhd = ByteData(100)
      ..setUint8(0, 0)
      ..setUint32(12, 1000)
      ..setUint32(16, 3000);
    final mvhdBytes = mvhd.buffer.asUint8List();
    final payload = BytesBuilder()
      ..add(<int>[0, 0, 0, 108])
      ..add('mvhd'.codeUnits)
      ..add(mvhdBytes);
    // trak > tkhd (نسخة 0) بعرض 320 وارتفاع 240 كـ16.16.
    final tkhd = ByteData(92)
      ..setUint8(0, 0)
      ..setUint32(76, 320 << 16)
      ..setUint32(80, 240 << 16);
    final tkhdBox = BytesBuilder()
      ..add(<int>[0, 0, 0, 92])
      ..add('tkhd'.codeUnits)
      ..add(tkhd.buffer.asUint8List());
    final tkhdBytes = tkhdBox.toBytes();
    final trakBox = BytesBuilder()
      ..add(<int>[0, 0, 0, 8 + tkhdBytes.length])
      ..add('trak'.codeUnits)
      ..add(tkhdBytes);
    payload.add(trakBox.toBytes());
    final moovPayload = payload.toBytes();
    final file = BytesBuilder()
      ..add(<int>[0, 0, 0, 8 + moovPayload.length])
      ..add('moov'.codeUnits)
      ..add(moovPayload);
    final media = StatusMediaBytes(
      bytes: file.toBytes(),
      name: 'مقطع.mp4',
      mime: 'video/mp4',
      isVideo: true,
    );

    await pumpComposer(
      tester,
      repository,
      pickMedia: ({bool video = false}) async => media,
    );
    await tester.tap(find.byTooltip('إضافة فيديو'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.publishedImages.single['kind'], 'video');
    expect(repository.publishedImages.single['durationMs'], 3000);
    // المقاس من tkhd/stsd في نفس الملف.
    expect(repository.publishedImages.single['width'], 320);
    expect(repository.publishedImages.single['height'], 240);
  });

  testWidgets('فشل النشر بيظهر رسالة والزرار يشتغل تاني', (tester) async {
    final repository = FakeStatusRepository()
      ..publishError = StateError('boom');
    await pumpComposer(tester, repository);

    await tester.enterText(find.byType(TextField), 'حالة');
    await tester.pump();
    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('النشر فشل، جرّب تاني'), findsWidgets);
    // الرسالة بتظهر كمان في SnackBar عشان تبان حتى لو السطر تحت الحقل متغطي.
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('فشل رفع الملف برسالة واضحة ومفيش صف', (tester) async {
    final repository = FakeStatusRepository()
      ..publishError = StatusMediaUploadException('put', 404);
    final media = StatusMediaBytes(
      bytes: Uint8List.fromList(<int>[0, 1, 2, 3]),
      name: 'photo.jpg',
      mime: 'image/jpeg',
    );
    await pumpComposer(
      tester,
      repository,
      pickMedia: ({bool video = false}) async => media,
    );
    await tester.tap(find.byTooltip('إضافة صورة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('مقدرتش أرفع الملف، جرّب تاني'), findsWidgets);
    expect(repository.publishedImages, isEmpty);
  });

  testWidgets('ملف mp4 جاي من مسار الصور بيتنشر فيديو مش صورة', (tester) async {
    final repository = FakeStatusRepository();
    // المنتقي رجّع النوع غلط (صورة) لكن الملف mp4 — التصنيف لازم يصحّح.
    final media = StatusMediaBytes(
      bytes: Uint8List.fromList(<int>[0, 1, 2, 3]),
      name: 'qa-status-4s.mp4',
      mime: 'image/jpeg',
      isVideo: false,
    );
    await pumpComposer(
      tester,
      repository,
      pickMedia: ({bool video = false}) async => media,
    );
    await tester.tap(find.byTooltip('إضافة صورة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byTooltip('شيل الفيديو'), findsOneWidget);
    expect(find.byTooltip('شيل الصورة'), findsNothing);

    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.publishedImages, hasLength(1));
    expect(repository.publishedImages.single['kind'], 'video');
    expect(repository.publishedImages.single['mime'], 'video/mp4');
  });

  testWidgets('ملف jpg بيفضل صورة', (tester) async {
    final repository = FakeStatusRepository();
    final media = StatusMediaBytes(
      bytes: Uint8List.fromList(<int>[0, 1, 2, 3]),
      name: 'photo.jpg',
      mime: 'image/jpeg',
    );
    await pumpComposer(
      tester,
      repository,
      pickMedia: ({bool video = false}) async => media,
    );
    await tester.tap(find.byTooltip('إضافة صورة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byTooltip('شيل الصورة'), findsOneWidget);
    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(repository.publishedImages.single['kind'], 'image');
  });

  testWidgets('تبديل المعاينة ما بيسيبش حقل نص زيادة', (tester) async {
    final handle = tester.ensureSemantics();
    final repository = FakeStatusRepository();
    await pumpComposer(tester, repository);

    await tester.enterText(find.byType(TextField).first, 'حالة');
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);

    // ٣ تبديلات ورا بعض: لازم يفضل حقل واحد بس ونصه زي ما هو.
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('معاينة'));
      await tester.pump();
      await tester.tap(find.byTooltip('معاينة'));
      await tester.pump();
    }

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('حالة'), findsOneWidget);
    expect(textFieldSemantics(tester), 1);
    handle.dispose();
  });

  testWidgets('فيديو بيتنشر بنوع video', (tester) async {
    final repository = FakeStatusRepository();
    final media = StatusMediaBytes(
      bytes: Uint8List.fromList(<int>[0, 1, 2, 3]),
      name: 'مقطع.webm',
      mime: 'video/webm',
      isVideo: true,
    );

    await pumpComposer(
      tester,
      repository,
      pickMedia: ({bool video = false}) async => media,
    );
    await tester.tap(find.byTooltip('إضافة فيديو'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('فيديو جاهز'), findsOneWidget);

    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.publishedImages, hasLength(1));
    expect(repository.publishedImages.single['name'], 'مقطع.webm');
    expect(repository.publishedImages.single['mime'], 'video/webm');
    expect(repository.publishedImages.single['kind'], 'video');
  });

  testWidgets('عرض 320: الثمانية ألوان كلهم جوه الشاشة من غير قص',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repository = FakeStatusRepository();
    await pumpComposer(tester, repository);

    expect(tester.takeException(), isNull);
    for (var i = 0; i < 8; i++) {
      final rect =
          tester.getRect(find.byKey(ValueKey<String>('status-color-$i')));
      expect(rect.left, greaterThanOrEqualTo(0), reason: 'لون $i خارج الشاشة');
      expect(rect.right, lessThanOrEqualTo(320), reason: 'لون $i متقصوص');
    }
    expect(find.byTooltip('إضافة صورة'), findsOneWidget);
    expect(find.byTooltip('إضافة فيديو'), findsOneWidget);
    final publish = tester.getRect(find.text('نشر'));
    expect(publish.left, greaterThanOrEqualTo(0));
    expect(publish.right, lessThanOrEqualTo(320));
  });

  testWidgets('عرض 320: وضع الصورة والتعليق جوه الشاشة', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repository = FakeStatusRepository();
    final media = StatusMediaBytes(
      bytes: base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      ),
      name: 'صورة.png',
      mime: 'image/png',
    );
    await pumpComposer(tester, repository,
        pickMedia: ({bool video = false}) async => media);
    await tester.tap(find.byTooltip('إضافة صورة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    final field = tester.getRect(find.byType(TextField));
    expect(field.left, greaterThanOrEqualTo(0));
    expect(field.right, lessThanOrEqualTo(320));
    expect(field.width, greaterThan(80));
    expect(find.byTooltip('استبدال الملف'), findsOneWidget);
    expect(find.byTooltip('شيل الصورة'), findsOneWidget);
  });

  testWidgets('«معاينة» في وضع الصورة بتشيل أدوات التحرير', (tester) async {
    // العيب: زرار «معاينة» كان بيقلّب `_previewing` بس شجرة وضع الصورة
    // مكانتش بتقراه — الزرار ميّت في وضع الصورة.
    final repository = FakeStatusRepository();
    final media = StatusMediaBytes(
      bytes: base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      ),
      name: 'صورة.png',
      mime: 'image/png',
    );
    await pumpComposer(tester, repository,
        pickMedia: ({bool video = false}) async => media);
    await tester.tap(find.byTooltip('إضافة صورة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byTooltip('استبدال الملف'), findsOneWidget);

    await tester.tap(find.byTooltip('معاينة'));
    await tester.pump();
    expect(find.byTooltip('استبدال الملف'), findsNothing,
        reason: 'المعاينة بتخفي أدوات التحرير');
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.byTooltip('معاينة'));
    await tester.pump();
    expect(find.byTooltip('استبدال الملف'), findsOneWidget,
        reason: 'الرجوع من المعاينة بيرجّع الأدوات');
  });
}

/// عدد عقود «حقل نص» في شجرة الوصول الحالية.
int textFieldSemantics(WidgetTester tester) {
  final root = tester.binding.pipelineOwner.semanticsOwner?.rootSemanticsNode;
  if (root == null) return 0;
  var count = 0;
  void visit(SemanticsNode node) {
    if (node.getSemanticsData().hasFlag(SemanticsFlag.isTextField)) count++;
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(root);
  return count;
}
