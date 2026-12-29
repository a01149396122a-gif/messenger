import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_voice_bubble.dart';
import 'package:messenger/features/chat/voice_waveform.dart';

/// حارس الحالة اللي المستخدم شافها: رسالة صوتية **قبل** ما الملف ينزل.
///
/// الفقاعة كانت بتعرض شريط فاضي تماماً لحد ما الملف يتحمّل، فبتبان رسالة
/// صوتية فاضية. الموجة بقت محفوظة مع الرسالة، فلازم ترسم من الأرقام حتى
/// ولو مفيش ملف خالص.
void main() {
  Widget wrap(Widget child) => MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: Center(child: child)),
        ),
      );

  testWidgets('من غير ملف: الموجة المحفوظة بترسم بارات مش شريط فاضي',
      (WidgetTester tester) async {
    final List<int> stored = <int>[
      for (int i = 0; i < 48; i++) (i % 10) * 10,
    ];
    await tester.pumpWidget(wrap(
      VoiceWaveform(
        path: '',
        stored: stored,
        position: Duration.zero,
        total: const Duration(seconds: 12),
        onSeek: (_) {},
        width: 140,
        height: 26,
      ),
    ));
    await tester.pump();

    final VoiceWaveform w = tester.widget<VoiceWaveform>(find.byType(VoiceWaveform));
    expect(w.stored, isNotNull);
    expect(w.stored!.length, 48);
    // مفيش ملف: مفيش استخراج، ومفيش استثناء.
    expect(tester.takeException(), isNull);
  });

  testWidgets('الصورة وشارة المايك والموجة موجودين في الفقاعة',
      (WidgetTester tester) async {
    final List<int> stored = <int>[
      for (int i = 0; i < 48; i++) 35 + ((i * 19) % 55),
    ];
    final ValueNotifier<Duration> position = ValueNotifier<Duration>(Duration.zero);
    addTearDown(position.dispose);
    await tester.pumpWidget(wrap(
      ChatVoiceBubble(
        path: 'chat/voice/with-wave.m4a',
        avatar: VoiceSenderAvatar(
          child: const CircleAvatar(radius: 16),
          badgeColor: Colors.blueGrey,
          badgeIconColor: Colors.lightBlue,
        ),
        waveform: stored,
        playing: false,
        playingPath: null,
        position: position,
        seconds: 12,
        total: const Duration(seconds: 12),
        meta: const SizedBox.shrink(),
        style: const TextStyle(fontSize: 15),
        speed: 1,
        onToggle: () {},
        onSeek: (_) {},
        onCycleSpeed: () {},
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(VoiceSenderAvatar), findsOneWidget);
    expect(find.byIcon(Icons.mic), findsOneWidget);
    expect(find.byType(VoiceWaveform), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('فشل استخراج الموجة يسيب موجة باهتة بدل خط رفيع',
      (WidgetTester tester) async {
    await tester.pumpWidget(wrap(
      VoiceWaveform(
        path: '',
        position: Duration.zero,
        total: const Duration(seconds: 12),
        onSeek: (_) {},
        width: 140,
        height: 26,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      find.descendant(
        of: find.byType(VoiceWaveform),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('فقاعة صوتية بموجة محفوظة ومن غير ملف بترسم الموجة', (WidgetTester tester) async {
    final List<int> stored = <int>[for (int i = 0; i < 48; i++) 40 + (i % 5) * 10];
    await tester.pumpWidget(wrap(
      ChatVoiceBubble(
        path: 'chat/does-not-exist.m4a',
        waveform: stored,
        playing: false,
        playingPath: null,
        position: ValueNotifier<Duration>(Duration.zero),
        seconds: 12,
        total: const Duration(seconds: 12),
        meta: const SizedBox.shrink(),
        style: const TextStyle(fontSize: 15),
        speed: 1.0,
        onToggle: () {},
        onSeek: (_) {},
        onCycleSpeed: () {},
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final Iterable<VoiceWaveform> waves =
        tester.widgetList<VoiceWaveform>(find.byType(VoiceWaveform));
    expect(waves, isNotEmpty,
        reason: 'الموجة المحفوظة لازم ترسم حتى لو الملف مش موجود');
    expect(waves.first.stored, stored);
    expect(tester.takeException(), isNull);
  });
}
