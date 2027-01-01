import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/data/status_media.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// حدود النشر في شاشة الحالة: مدة الفيديو، وسلوك الإلغاء.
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

  /// MP4 صغير فيه `moov > mvhd` بمدة [durationMs] بالملي ثانية.
  StatusMediaBytes videoWithDuration(int durationMs) {
    final mvhd = ByteData(100)
      ..setUint8(0, 0)
      ..setUint32(12, 1000)
      ..setUint32(16, durationMs);
    final payload = BytesBuilder()
      ..add(<int>[0, 0, 0, 108])
      ..add('mvhd'.codeUnits)
      ..add(mvhd.buffer.asUint8List());
    final moovPayload = payload.toBytes();
    final file = BytesBuilder()
      ..add(<int>[0, 0, 0, 8 + moovPayload.length])
      ..add('moov'.codeUnits)
      ..add(moovPayload);
    return StatusMediaBytes(
      bytes: file.toBytes(),
      name: 'مقطع.mp4',
      mime: 'video/mp4',
      isVideo: true,
    );
  }

  testWidgets('فيديو أطول من ٩٠ ثانية بيترفض برسالة واضحة قبل الرفع',
      (tester) async {
    final repository = FakeStatusRepository();
    final media = videoWithDuration(95000);

    await pumpComposer(
      tester,
      repository,
      pickMedia: ({bool video = false}) async => media,
    );
    await tester.tap(find.byTooltip('إضافة فيديو'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // الرسالة بتقول السبب، مش «النشر فشل».
    expect(find.text('الفيديو أطول من ٩٠ ثانية — اختار مقطع أقصر'),
        findsOneWidget);
    // ومفيش رفع حصل ولا زرار نشر شغال.
    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'نشر'),
    );
    expect(button.onPressed, isNull);
    expect(repository.publishedImages, isEmpty);
  });

  // ٧٥ ثانية: أطول من السقف القديم (٦٠) وأقصر من سقف واتساب (٩٠) — كانت
  // بتترفض قبل patch_185، ولازم تعدي دلوقتي.
  testWidgets('فيديو ٧٥ ثانية مقبول', (tester) async {
    final repository = FakeStatusRepository();
    final media = videoWithDuration(75000);

    await pumpComposer(
      tester,
      repository,
      pickMedia: ({bool video = false}) async => media,
    );
    await tester.tap(find.byTooltip('إضافة فيديو'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
        find.text('الفيديو أطول من ٩٠ ثانية — اختار مقطع أقصر'), findsNothing);

    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.publishedImages.single['durationMs'], 75000);
  });

  testWidgets('فيديو ٩٠ ثانية بالظبط مقبول', (tester) async {
    final repository = FakeStatusRepository();
    final media = videoWithDuration(90000);

    await pumpComposer(
      tester,
      repository,
      pickMedia: ({bool video = false}) async => media,
    );
    await tester.tap(find.byTooltip('إضافة فيديو'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
        find.text('الفيديو أطول من ٩٠ ثانية — اختار مقطع أقصر'), findsNothing);

    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.publishedImages.single['durationMs'], 90000);
  });

  testWidgets('الإلغاء وسط الرفع بيقطع النشر: مفيش حالة ومفيش رسالة فشل',
      (tester) async {
    final repository = FakeStatusRepository();
    repository.publishGate = Completer<void>();
    final media = videoWithDuration(6000);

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

    // المستخدم قفل الشاشة والرفع لسه شغال.
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pump();

    repository.publishGate!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.publishedImages, isEmpty);
    expect(find.text('مقدرتش أرفع الملف، جرّب تاني'), findsNothing);
    expect(find.text('النشر فشل، جرّب تاني'), findsNothing);
  });

  testWidgets('نص فيه إيموجي مركّب أطول من حد الداتابيز بيترفض برسالة',
      (tester) async {
    final repository = FakeStatusRepository();
    await pumpComposer(tester, repository);

    // ٧٠٠ حرف ظاهر، بس كل واحد منهم ٧ نقاط كود — الداتابيز بترفضهم (23514).
    await tester.enterText(find.byType(TextField), '👨‍👩‍👧‍👦' * 700);
    await tester.pump();
    await tester.tap(find.text('نشر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
        find.text('الحالة أطول من الحد المسموح — قصّرها شوية'), findsOneWidget);
    expect(repository.publishedText, isEmpty);
  });

  testWidgets('شاشة النشر بتقول الجمهور المتوقع قبل النشر', (tester) async {
    final repository = FakeStatusRepository()
      ..audience = 'الحالة هتظهر لأصحابك في قائمة جهات الاتصال';
    await pumpComposer(tester, repository);

    expect(
      find.text('الحالة هتظهر لأصحابك في قائمة جهات الاتصال'),
      findsOneWidget,
    );
  });

  testWidgets('من غير جمهور معروف السطر ما بيتعرضش', (tester) async {
    final repository = FakeStatusRepository();
    await pumpComposer(tester, repository);

    expect(find.textContaining('هتظهر'), findsNothing);
  });

  test('statusAudienceLabel بتحوّل القيم للتلات حالات', () {
    expect(statusAudienceLabel('everyone'), contains('كل اللي'));
    // الصياغة القديمة كانت «أصحابك» — وده كان بيوعد بحاجة غلط: القاعدة
    // قائمة يديرها المستخدم بنفسه، مش قائمة جهات الاتصال. الكود بقى يقول
    // ده بالنص (privacy_settings.dart:46-50) والتست يتبعه.
    expect(statusAudienceLabel('contacts'), contains('تختارهم بنفسك'));
    expect(statusAudienceLabel('nobody'), contains('لحد غيرك'));
    expect(statusAudienceLabel('anything-else'), isNull);
  });
}
