// المربع اللي بيظهر للميديا اللي لسه ما اتنزّلتش: الحالات التلاتة مختلفة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/features/chat/manual_media_box.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/theme/app_theme.dart';

Widget _app(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? inner) => Directionality(
        textDirection: TextDirection.rtl,
        child: inner ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Center(
          child: SizedBox(width: 240, child: child),
        ),
      ),
    );

void main() {
  testWidgets('الحالة الأولى: مش متحمّل — النوع والحجم وزرار «نزّل»',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(ManualMediaBox(
      kindLabel: 'صورة',
      sizeLabel: ' · ٢ م.ب',
      onDownload: () => taps++,
    )));

    expect(find.text('صورة · ٢ م.ب'), findsOneWidget);
    expect(find.text('نزّل'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing,
        reason: 'مفيش تنزيل شغّال، فمفيش شريط تقدم');
    expect(find.text('حاول تاني'), findsNothing,
        reason: 'لسه ما فشلش — الفشل ليه شكله');

    // دوسة على المربع كله بتنزّل، مش الزرار بس.
    await tester.tap(find.byType(ManualMediaBox));
    expect(taps, 1);
  });

  testWidgets('الحالة التانية: بيتنزّل — نسبة حقيقية وزرار مخفي',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(ManualMediaBox(
      kindLabel: 'فيديو',
      sizeLabel: ' · ٢.٤ م.ب',
      progress: 0.42,
      onDownload: () => taps++,
    )));

    expect(find.text('بننزّل… ${Ar.number(42)}٪'), findsOneWidget,
        reason: 'النسبة اللي المستخدم شايفها هي نسبة البايتات');
    final LinearProgressIndicator bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, closeTo(0.42, 0.001));
    expect(find.text('نزّل'), findsNothing);
    expect(find.text('حاول تاني'), findsNothing);

    // دوسة أثناء التنزيل مالهاش لازمة: محاولة تانية فوق الشغالة.
    await tester.tap(find.byType(ManualMediaBox), warnIfMissed: false);
    expect(taps, 0);
  });

  testWidgets('الحالة التالتة: فشل — السبب مصنّف وزرار «حاول تاني»',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(ManualMediaBox(
      kindLabel: 'رسالة صوتية',
      sizeLabel: ' · ٤٨ ك.ب',
      failure: VideoFailureReason.offline,
      onDownload: () => taps++,
    )));

    expect(find.text(videoFailureText(VideoFailureReason.offline)),
        findsOneWidget);
    expect(find.text('حاول تاني'), findsOneWidget);
    expect(find.textContaining('رسالة صوتية'), findsNothing,
        reason: 'وقت الفشل السبب هو اللي بيبان، مش نوع المحتوى');
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await tester.tap(find.text('حاول تاني'));
    expect(taps, 1);
  });
}
