import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_media.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// GIF صالح ١×١ — أصغر حاجة بيفتحها المشغّل.
final Uint8List _tinyGif = Uint8List.fromList(<int>[
  0x47, 0x49, 0x46, 0x38, 0x39, 0x61, // GIF89a
  0x01, 0x00, 0x01, 0x00, 0x80, 0x00, 0x00,
  0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF,
  0x21, 0xF9, 0x04, 0x01, 0x00, 0x00, 0x00, 0x00,
  0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
  0x02, 0x02, 0x44, 0x01, 0x00, 0x3B,
]);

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

  Future<void> pickImage(WidgetTester tester) async {
    await tester.tap(find.byTooltip('إضافة صورة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('GIF في الستوري بيوصل للنشر بنوعه، زي الشات', (tester) async {
    final repository = FakeStatusRepository();
    final gif = StatusMediaBytes(
      bytes: _tinyGif,
      name: 'story.gif',
      mime: 'image/gif',
    );
    await pumpComposer(
      tester,
      repository,
      pickMedia: ({bool video = false}) async => gif,
    );

    await pickImage(tester);
    expect(repository.publishedImages, isEmpty);

    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.publishedImages, hasLength(1));
    expect(repository.publishedImages.single['mime'], 'image/gif');
    expect(repository.publishedImages.single['isVideo'], isFalse);
  });

  testWidgets('نوع مرفوض بيقول سببه مش «النشر فشل»', (tester) async {
    final repository = FakeStatusRepository();
    repository.publishError = const StatusMediaUnsupported(
      'النوع ده مش مدعوم في الحالة. المسموح: صور JPEG أو PNG أو WebP أو GIF',
    );
    await pumpComposer(
      tester,
      repository,
      pickMedia: ({bool video = false}) async => StatusMediaBytes(
        bytes: _tinyGif,
        name: 'story.gif',
        mime: 'image/gif',
      ),
    );

    await pickImage(tester);
    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('مش مدعوم في الحالة'), findsWidgets);
    expect(find.textContaining('النشر فشل'), findsNothing);
  });

  testWidgets('صورة صغيرة بتملا المعاينة مش بترسم بحجمها الأصلي', (tester) async {
    final repository = FakeStatusRepository();
    await pumpComposer(
      tester,
      repository,
      pickMedia: ({bool video = false}) async => StatusMediaBytes(
        bytes: _tinyGif,
        name: 'story.gif',
        mime: 'image/gif',
      ),
    );
    await pickImage(tester);

    final Size screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final Size imageSize = tester.getSize(find.byType(Image));
    // ignore: avoid_print
    print('STORY preview screen=$screen image=$imageSize');

    // الصورة ١×١ بكسل: قبل الإصلاح كانت بترسم ١×١ في نص شاشة فاضية.
    expect(imageSize.width, greaterThan(screen.width * 0.8));
    expect(imageSize.height, greaterThan(screen.height * 0.3));
  });
}
