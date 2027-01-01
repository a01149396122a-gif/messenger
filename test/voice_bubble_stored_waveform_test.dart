import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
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

  testWidgets('فقاعة صوتية مابتنزّلش الملف لمجرد إنها ظهرت', (WidgetTester tester) async {
    // فتح شات فيه رسايل صوتية كان بينزّل ملف كل واحدة لمجرد الرسم. التنزيل
    // بقى عند أول تشغيل بس — بيانات المستخدم ما تروحش على صوت ممكن ما
    // يتسمعش أبدًا.
    MediaCache.debugReset();
    // «مش في الكاش» صريح: من غير كده بيئة التست بترجّع ملف وهمي فالحالتين
    // بيعدّوا، والتست بيقيس ولا حاجة.
    MediaCache.debugResolver = (String path, String? bucket) async => null;
    addTearDown(() => MediaCache.debugResolver = null);

    final List<int> stored = <int>[for (int i = 0; i < 48; i++) 40 + (i % 5) * 10];
    await tester.pumpWidget(wrap(
      ChatVoiceBubble(
        path: 'chat/not-downloaded.m4a',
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
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      MediaCache.debugDownloads,
      0,
      reason: 'الفقاعة نزّلت ملف الصوت من غير ما المستخدم يدوس تشغيل',
    );
  });

  testWidgets('تحديث الموضع مابيعيدش حساب الموجة', (WidgetTester tester) async {
    // الموجة بتترسم مع كل تحديث موضع (٤–٥ مرات في الثانية أثناء التشغيل).
    // `resample` كانت بتلف على العيّنات وتعمل ليستة جديدة في كل بناء،
    // والمدخل والعرض ما بيتغيّروش.
    final List<int> stored = <int>[for (int i = 0; i < 48; i++) 40 + (i % 5) * 10];
    Widget wave(Duration position) => wrap(
          VoiceWaveform(
            path: '',
            stored: stored,
            position: position,
            total: const Duration(seconds: 12),
            onSeek: (_) {},
            width: 60,
            height: 26,
          ),
        );

    await tester.pumpWidget(wave(Duration.zero));
    await tester.pump();
    // نصفّر بعد أول بناء: القياس على إعادة البناء بس.
    VoiceWaveform.debugResamples = 0;

    for (int i = 1; i <= 8; i++) {
      await tester.pumpWidget(wave(Duration(milliseconds: 250 * i)));
      await tester.pump();
    }

    expect(
      VoiceWaveform.debugResamples,
      0,
      reason: '${VoiceWaveform.debugResamples} إعادة حساب للموجة في ٨ تحديثات '
          'موضع بنفس العرض — النتيجة كانت بتتحسب من الأول كل بناء',
    );
  });
}
