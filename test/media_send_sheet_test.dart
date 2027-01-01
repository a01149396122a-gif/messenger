import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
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
    // الشيت في التطبيق بيتعرض RTL؛ التست لازم يقيس نفس الهندسة.
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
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
    expect(find.text('الأصلي ٥.٠ م.ب'), findsOneWidget);
    expect(find.textContaining('وفّرت ٩٤٪'), findsOneWidget);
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

  // عيب بصري: وانت مستني الضغط الزرار بيفقد خلفيته الذهبية تمامًا (Material
  // بيرجّعه لألوانه المعطّلة الشفافة)، فيبقى نص رمادي عايم جنب «إلغاء» من
  // غير أي شكل زرار — المستخدم ما بيعرفش إن فيه زرار إرسال هناك.
  testWidgets('وانت مستني الضغط: زرار «بنضغط…» بيفضل له شكل زرار باين',
      (tester) async {
    await _open(
      tester,
      state: const MediaSendProgress(
        originalBytes: 8 * 1024 * 1024,
        busy: true,
        progress: 0.4,
      ),
    );
    final FilledButton button = tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'بنضغط…'));
    final Color? fill = button.style?.backgroundColor
        ?.resolve(<WidgetState>{WidgetState.disabled});
    expect(fill, isNotNull, reason: 'الزرار المعطّل مالوش خلفية محددة');
    expect(fill!.a, greaterThan(0.3),
        reason: 'خلفية الزرار شبه شفافة — بيبان نص عايم مش زرار');
  });

  // النص تحت مفتاح «الجودة الأصلية» كان بيعيد عنوان المفتاح نفسه
  // («بجودتها الأصلية من غير ضغط») فمكانش بيقول للمستخدم إيه اللي بيتغير.
  testWidgets('سطر الجودة الأصلية بيقول النتيجة مش عنوان المفتاح',
      (tester) async {
    await _open(
      tester,
      state: const MediaSendProgress(
        originalBytes: 12 * 1024 * 1024,
        compressedBytes: 900 * 1024,
      ),
    );
    expect(
      find.text('بتتبعت من غير ضغط، فالملف يبقى أكبر والرفع ياخد وقت أطول'),
      findsOneWidget,
    );
  });

  // الفيديو كان بياخد نص الصورة: «الصورة أصغر من إنها تتحسن بالضغط».
  testWidgets('فيديو من غير نسخة أصغر: النص بيتكلم عن الفيديو مش الصورة',
      (tester) async {
    await _open(
      tester,
      kind: MediaSendKind.video,
      state: const MediaSendProgress(originalBytes: 3 * 1024 * 1024),
    );
    expect(find.text('الفيديو أصغر من إنه يتضغط'), findsOneWidget);
    expect(find.text('الصورة أصغر من إنها تتحسن بالضغط'), findsNothing);
  });

  // على عرض جهاز عبدالله (٤١٢dp) الشريحة الخضرا كانت لازقة في آخر الكلمة
  // (مسافة ٤dp = صفر بصريًا) والنص بيتعصر فيتقصّ عند صندوق الصورة.
  testWidgets('على ٤١٢: الشريحة مش لازقة في الحجم والنص مش متقصّ',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _open(
      tester,
      state: const MediaSendProgress(
        originalBytes: 4200000,
        compressedBytes: 620000,
        progress: 1,
      ),
    );
    final Finder text = find.textContaining('هيتبعت');
    final Finder chip = find.textContaining('وفّرت');
    expect(text, findsOneWidget);
    expect(chip, findsOneWidget);

    final Rect textRect = tester.getRect(text);
    final Rect chipRect = tester.getRect(chip);
    // RTL: الشريحة على شمال النص. مقبول اتنين: مسافة حقيقية (٨dp+) على نفس
    // السطر، أو الشريحة نزلت سطر لوحدها. المرفوض إنها تلزق في الكلمة.
    final bool sameLine = (chipRect.top - textRect.top).abs() < 2;
    // المسافة أياً كان اتجاه السطر (التست بيرندر LTR، التطبيق RTL).
    final double gap = (textRect.left - chipRect.right) > 0
        ? textRect.left - chipRect.right
        : chipRect.left - textRect.right;
    expect(
      !sameLine || gap >= 8,
      isTrue,
      reason: 'الشريحة لازقة في النص (مسافة ${gap}dp على نفس السطر)',
    );
    expect(chipRect.top, greaterThanOrEqualTo(textRect.top - 0.5),
        reason: 'الشريحة فوق النص');

    final RenderParagraph paragraph =
        tester.renderObject<RenderParagraph>(text);
    expect(
      paragraph.size.width,
      greaterThanOrEqualTo(
          paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5),
      reason: 'النص معصور ومتقصّ',
    );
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
    expect(find.text('مش هيصغر أكتر، هيتبعت زي ما هو'), findsOneWidget);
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
