import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_voice_bubble.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';

/// لقطة فقاعة الصوت: واقفة وشغالة — للتحقق البصري من بنيتها.
///
/// flutter test test/p27_voice_shot_test.dart --update-goldens
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('voice bubble internals', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final ValueNotifier<Duration> pos =
        ValueNotifier<Duration>(const Duration(seconds: 7));
    addTearDown(pos.dispose);
    final List<int> wave = <int>[
      for (int i = 0; i < 48; i++) 20 + ((i * 37) % 70),
    ];

    Widget bubble({required bool playing}) {
      return Builder(
        builder: (BuildContext context) => ChatVoiceBubble(
          path: 'voice/v1.m4a',
          playing: playing,
          playingPath: playing ? 'voice/v1.m4a' : null,
          position: pos,
          seconds: 23,
          total: const Duration(seconds: 23),
          waveform: wave,
          speed: 1,
          meta: Text(
            '١١:٠٤ ص ✓✓',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          style: Theme.of(context).textTheme.labelSmall!,
          onToggle: () {},
          onSeek: (_) {},
          onCycleSpeed: () {},
        ),
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(
          brightness: Brightness.dark,
          palette: AppPalette.waDark,
        ),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                bubble(playing: false),
                const SizedBox(height: 16),
                bubble(playing: true),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/p27/voice_bubble.png'),
    );
  });
}
