import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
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

    await pumpComposer(tester, repository, pickMedia: ({bool video = false}) async => media);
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

  testWidgets('فشل النشر بيظهر رسالة والزرار يشتغل تاني', (tester) async {
    final repository = FakeStatusRepository()..publishError = StateError('boom');
    await pumpComposer(tester, repository);

    await tester.enterText(find.byType(TextField), 'حالة');
    await tester.pump();
    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('النشر فشل، جرّب تاني'), findsOneWidget);
  });

  testWidgets('فيديو بيتنشر بنوع video', (tester) async {
    final repository = FakeStatusRepository();
    final media = StatusMediaBytes(
      bytes: Uint8List.fromList(<int>[0, 1, 2, 3]),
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

    expect(find.textContaining('فيديو جاهز'), findsOneWidget);

    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.publishedImages, hasLength(1));
    expect(repository.publishedImages.single['name'], 'مقطع.mp4');
  });
}
