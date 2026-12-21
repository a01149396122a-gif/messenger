import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/features/chat/media_send_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

Future<MediaSendChoice?> _open(
  WidgetTester tester, {
  required MediaSendProgress state,
  MediaSendKind kind = MediaSendKind.image,
  bool preferOriginal = false,
}) async {
  final progress = ValueNotifier<MediaSendProgress>(state);
  addTearDown(progress.dispose);
  MediaSendChoice? choice;
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () async {
              choice = await showMediaSendSheet(
                context: context,
                kind: kind,
                progress: progress,
                preferOriginal: preferOriginal,
              );
            },
            child: const Text('افتح'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('افتح'));
  await tester.pumpAndSettle();
  return choice;
}

void main() {
  testWidgets('بيعرض الحجم قبل وبعد ونسبة التوفير', (tester) async {
    await _open(
      tester,
      state: const MediaSendProgress(
        originalBytes: 5 * 1024 * 1024,
        compressedBytes: 320 * 1024,
      ),
    );
    expect(find.text('ابعت الصورة'), findsOneWidget);
    expect(find.text('الأصلي 5.0 م.ب'), findsOneWidget);
    expect(find.textContaining('وفّرت 94٪'), findsOneWidget);
  });

  testWidgets('الافتراضي بيبعت المضغوط', (tester) async {
    final progress = ValueNotifier<MediaSendProgress>(
      const MediaSendProgress(
        originalBytes: 5 * 1024 * 1024,
        compressedBytes: 320 * 1024,
      ),
    );
    addTearDown(progress.dispose);
    MediaSendChoice? choice;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                choice = await showMediaSendSheet(
                  context: context,
                  kind: MediaSendKind.image,
                  progress: progress,
                );
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ابعت'));
    await tester.pumpAndSettle();
    expect(choice, MediaSendChoice.compressed);
  });

  testWidgets('مفتاح الجودة الأصلية بيغيّر اللي بيتبعت', (tester) async {
    final progress = ValueNotifier<MediaSendProgress>(
      const MediaSendProgress(
        originalBytes: 5 * 1024 * 1024,
        compressedBytes: 320 * 1024,
      ),
    );
    addTearDown(progress.dispose);
    MediaSendChoice? choice;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                choice = await showMediaSendSheet(
                  context: context,
                  kind: MediaSendKind.image,
                  progress: progress,
                );
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الجودة الأصلية'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ابعت بالجودة الأصلية'));
    await tester.pumpAndSettle();
    expect(choice, MediaSendChoice.original);
  });

  testWidgets('وانت مستني الضغط: زرار الأصل شغال وزرار المضغوط مقفول',
      (tester) async {
    await _open(
      tester,
      state: const MediaSendProgress(
        originalBytes: 8 * 1024 * 1024,
        busy: true,
        progress: 0.4,
      ),
    );
    final compressedButton =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'بنضغط…'));
    expect(compressedButton.onPressed, isNull);
    expect(find.text('بنحسب الحجم بعد الضغط…'), findsOneWidget);
  });

  testWidgets('فشل الضغط: الزرار بيبعت زي ما هو', (tester) async {
    await _open(
      tester,
      state: const MediaSendProgress(
        originalBytes: 2 * 1024 * 1024,
        busy: false,
        failed: true,
      ),
    );
    expect(find.text('ابعت زي ما هو'), findsOneWidget);
    expect(find.text('مش هيصغر أكتر — هيتبعت زي ما هو'), findsOneWidget);
  });

  testWidgets('إلغاء بيرجع null', (tester) async {
    final progress = ValueNotifier<MediaSendProgress>(
      const MediaSendProgress(originalBytes: 1024),
    );
    addTearDown(progress.dispose);
    MediaSendChoice? choice;
    var finished = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                choice = await showMediaSendSheet(
                  context: context,
                  kind: MediaSendKind.video,
                  progress: progress,
                );
                finished = true;
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(finished, isTrue);
    expect(choice, isNull);
  });

  test('حساب التوفير مش بيرجع قيم غلط', () {
    const none = MediaSendProgress(originalBytes: 1000);
    expect(none.hasSmaller, isFalse);
    expect(none.savedFraction, 0);
    const bigger = MediaSendProgress(originalBytes: 1000, compressedBytes: 2000);
    expect(bigger.hasSmaller, isFalse);
    expect(bigger.savedFraction, 0);
    const half = MediaSendProgress(originalBytes: 1000, compressedBytes: 500);
    expect(half.hasSmaller, isTrue);
    expect(half.savedFraction, 0.5);
    const zeroOriginal = MediaSendProgress(originalBytes: 0, compressedBytes: 0);
    expect(zeroOriginal.savedFraction, 0);
  });
}
