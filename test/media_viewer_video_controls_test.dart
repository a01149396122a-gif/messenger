import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';

/// تحكّم الفيديو في العارض: بيختفي لوحده، الدوسة بتظهره، الدوسة المزدوجة
/// بتوقف/تشغّل، والسحب لتحت بيقفل.
Widget _host({
  required VoidCallback onPlayPause,
  required VoidCallback onDismiss,
  ValueChanged<Duration>? onSeek,
  ValueChanged<int>? onSkip,
  VoidCallback? onMute,
  VoidCallback? onSpeed,
  VoidCallback? onReplay,
  bool playing = true,
  bool ended = false,
}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: Scaffold(
      body: ViewerVideoControls(
        position: const Duration(seconds: 12),
        duration: const Duration(minutes: 2),
        playing: playing,
        ended: ended,
        muted: false,
        speed: 1,
        onPlayPause: onPlayPause,
        onSeek: onSeek ?? (_) {},
        onSkip: onSkip ?? (_) {},
        onMute: onMute ?? () {},
        onSpeed: onSpeed ?? () {},
        onReplay: onReplay ?? () {},
        onDismiss: onDismiss,
        child: const ColoredBox(color: Color(0xFF000000)),
      ),
    ),
  );
}

double _opacity(WidgetTester tester) {
  final Finder f = find.byKey(ViewerVideoControls.controlsKey);
  return tester.widget<AnimatedOpacity>(f).opacity;
}

void main() {
  testWidgets('التحكم بيختفي لوحده بعد ٣ ثواني وهو شغال', (WidgetTester tester) async {
    await tester.pumpWidget(_host(onPlayPause: () {}, onDismiss: () {}));
    expect(_opacity(tester), 1);

    await tester.pump(const Duration(seconds: 2));
    expect(_opacity(tester), 1, reason: 'لسه ما وصلش للمهلة');

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0, reason: 'بعد المهلة التحكم بيختفي');
  });

  testWidgets('دوسة واحدة بتظهر التحكم تاني', (WidgetTester tester) async {
    await tester.pumpWidget(_host(onPlayPause: () {}, onDismiss: () {}));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0);

    await tester.tapAt(const Offset(200, 200));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_opacity(tester), 1);
  });

  testWidgets('دوسة مزدوجة بتوقف/تشغّل', (WidgetTester tester) async {
    int calls = 0;
    await tester.pumpWidget(
      _host(onPlayPause: () => calls++, onDismiss: () {}),
    );
    await tester.tapAt(const Offset(200, 200));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(const Offset(200, 200));
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls, 1, reason: 'دوسة مزدوجة واحدة = تشغيل/إيقاف واحد');
  });

  testWidgets('السحب لتحت بيقفل الفيديو', (WidgetTester tester) async {
    int dismiss = 0;
    await tester.pumpWidget(
      _host(onPlayPause: () {}, onDismiss: () => dismiss++),
    );
    await tester.drag(find.byType(ViewerVideoControls), const Offset(0, 140));
    await tester.pump();
    expect(dismiss, 1);
    // تفريغ مؤقت إخفاء التحكم قبل نهاية التست.
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('السحب لفوق مش بيقفل', (WidgetTester tester) async {
    int dismiss = 0;
    await tester.pumpWidget(
      _host(onPlayPause: () {}, onDismiss: () => dismiss++),
    );
    await tester.drag(find.byType(ViewerVideoControls), const Offset(0, -140));
    await tester.pump();
    expect(dismiss, 0);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('تقديم/تأخير ١٠ ثواني، الكتم والسرعة بيندوا', (WidgetTester tester) async {
    final List<int> skips = <int>[];
    int mute = 0;
    int speed = 0;
    await tester.pumpWidget(_host(
      onPlayPause: () {},
      onDismiss: () {},
      onSkip: skips.add,
      onMute: () => mute++,
      onSpeed: () => speed++,
    ));
    await tester.tap(find.byKey(ViewerVideoControls.skipBackKey));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(ViewerVideoControls.skipForwardKey));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(ViewerVideoControls.muteKey));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(ViewerVideoControls.speedKey));
    await tester.pump(const Duration(milliseconds: 400));
    expect(skips, <int>[-10, 10]);
    expect(mute, 1);
    expect(speed, 1);
  });

  testWidgets('في الآخر بيبان زر إعادة التشغيل', (WidgetTester tester) async {
    int replay = 0;
    await tester.pumpWidget(_host(
      onPlayPause: () {},
      onDismiss: () {},
      onReplay: () => replay++,
      playing: false,
      ended: true,
    ));
    expect(find.byKey(ViewerVideoControls.replayKey), findsOneWidget);
    expect(find.byKey(ViewerVideoControls.playPauseKey), findsNothing);
    await tester.tap(find.byKey(ViewerVideoControls.replayKey));
    await tester.pump(const Duration(milliseconds: 400));
    expect(replay, 1);
  });

  testWidgets('شريط التقدم بيدّي الموضع الصح', (WidgetTester tester) async {
    Duration? seeked;
    await tester.pumpWidget(_host(
      onPlayPause: () {},
      onDismiss: () {},
      onSeek: (Duration d) => seeked = d,
    ));
    final Slider slider =
        tester.widget<Slider>(find.byKey(ViewerVideoControls.seekKey));
    expect(slider.max, 120000);
    expect(slider.value, 12000);
    slider.onChanged!(60000);
    await tester.pump();
    expect(seeked, const Duration(minutes: 1));
  });
}
