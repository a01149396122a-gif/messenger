import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_voice_bubble.dart';
import 'package:messenger/features/chat/voice_waveform.dart';
import 'package:messenger/theme/design_tokens.dart';

/// فقاعة الصوت: العرض من المدة، والدوس بيشغّل، والتسجيلات القديمة اللي
/// اتحفظت `.mp4` أو من غير امتداد بتتعرض كصوت مش كصف خربان.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('عرض الفقاعة ثابت', () {
    testWidgets('٣ ثواني و٦٠ ثانية بنفس العرض زي واتساب', (tester) async {
      MediaCache.debugResolver = (String path, String? bucketId) async => null;
      addTearDown(() => MediaCache.debugResolver = null);

      Future<double> bubbleWidth(int seconds) async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Center(
              child: ChatVoiceBubble(
                path: 'chat/1/me/w$seconds.m4a',
                playing: false,
                playingPath: null,
                position: ValueNotifier<Duration>(Duration.zero),
                seconds: seconds,
                total: Duration(seconds: seconds),
                meta: const SizedBox.shrink(),
                style: const TextStyle(),
                speed: 1,
                onToggle: () {},
                onSeek: (_) {},
                onCycleSpeed: () {},
              ),
            ),
          ),
        ));
        await tester.pump();
        return tester.getSize(find.byType(ChatVoiceBubble)).width;
      }

      expect(await bubbleWidth(3), Sizes.voiceBubbleWidth);
      expect(await bubbleWidth(60), Sizes.voiceBubbleWidth,
          reason: 'الفقاعة كانت بتطول مع المدة؛ المفروض عرض ثابت زي واتساب');
    });
  });

  group('isVoicePlayable', () {
    ChatMessage voice({String? path, String? mime}) => ChatMessage(
          id: 'm1',
          chatId: 'chat-1',
          seq: 1,
          senderId: 'me',
          content: '',
          type: 'voice',
          createdAt: DateTime(2026, 12, 20),
          metadata: <String, dynamic>{
            if (path != null) 'path': path,
            if (mime != null) 'mime': mime,
          },
        );

    test('m4a عادي', () {
      expect(voice(path: 'chat/1/me/x_voice.m4a').isVoicePlayable, isTrue);
    });

    test('mp4 قديم بالـmime الصوتي', () {
      expect(
        voice(path: 'chat/1/me/x_voice.mp4', mime: 'audio/mp4')
            .isVoicePlayable,
        isTrue,
      );
    });

    test('من غير امتداد بس الـmime صوت', () {
      expect(
        voice(path: 'chat/1/me/x_voice', mime: 'audio/mp4').isVoicePlayable,
        isTrue,
      );
    });

    test('مسار صورة مش صوت', () {
      expect(
        voice(path: 'chat/1/me/x.png', mime: 'image/png').isVoicePlayable,
        isFalse,
      );
    });

    test('من غير مسار', () {
      expect(voice().isVoicePlayable, isFalse);
    });
  });

  group('الملف بيتنزّل ومابيتحبسش null', () {
    testWidgets('الفقاعة بتعيد المحاولة لما الملف يوصل', (tester) async {
      var calls = 0;
      MediaCache.debugResolver = (String path, String? bucketId) async {
        calls++;
        return calls == 1 ? null : File('${Directory.systemTemp.path}/v.m4a');
      };
      ChatVoiceBubble.retryAfter = Duration.zero;
      addTearDown(() {
        MediaCache.debugResolver = null;
        ChatVoiceBubble.retryAfter = const Duration(seconds: 20);
      });

      Widget bubble() => MaterialApp(
            home: Scaffold(
              body: ChatVoiceBubble(
                path: 'chat/1/me/never_seen_before.m4a',
                playing: false,
                playingPath: null,
                position: ValueNotifier<Duration>(Duration.zero),
                seconds: 20,
                total: const Duration(seconds: 20),
                meta: const SizedBox.shrink(),
                style: const TextStyle(),
                speed: 1,
                onToggle: () {},
                onSeek: (_) {},
                onCycleSpeed: () {},
              ),
            ),
          );

      await tester.pumpWidget(bubble());
      await tester.pumpAndSettle();
      expect(find.byType(VoiceWaveform), findsNothing,
          reason: 'مفيش ملف لسه، المفروض أعمدة باهتة');

      // إعادة بناء: الـnull المفروض مايكونش اتحبس في الكاش.
      // pumpAndSettle هنا بيعلّق: استخراج الموجة من الملف بيسيب فريمات.
      await tester.pumpWidget(bubble());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(calls, greaterThan(1),
          reason: 'الـnull اتحبس، فمفيش محاولة تنزيل تانية');
      expect(find.byType(VoiceWaveform), findsOneWidget,
          reason: 'الملف وصل والموجة ما ظهرتش');
    });
  });

  group('الدوس بيشغّل', () {
    testWidgets('الدوس على الفقاعة بينادي onToggle', (tester) async {
      // مفيش تنزيل في الاختبار: الموجة بتقع على أيقونتها.
      MediaCache.debugResolver = (String path, String? bucketId) async => null;
      addTearDown(() => MediaCache.debugResolver = null);

      var toggles = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ChatVoiceBubble(
            path: 'chat/1/me/x_voice.m4a',
            playing: false,
            playingPath: null,
            position: ValueNotifier<Duration>(Duration.zero),
            seconds: 12,
            total: const Duration(seconds: 12),
            meta: const SizedBox.shrink(),
            style: const TextStyle(),
            speed: 1,
            onToggle: () => toggles++,
            onSeek: (_) {},
            onCycleSpeed: () {},
          ),
        ),
      ));
      await tester.pump();

      await tester.tap(find.byType(ChatVoiceBubble));
      await tester.pump();

      expect(toggles, 1, reason: 'الدوس ما وصلش للمشغل');
    });
  });
}
