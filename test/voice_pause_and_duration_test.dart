import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' show ProcessingState;
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/voice_progress.dart';

/// عيوب مؤشر الصوت المبلّغ عنها من فحص ٣٤١:
/// ١) الإيقاف المؤقت كان بينهي التشغيل ويرجّع للأول.
/// ٢) الشريط كان بيوقف على المدة المخزّنة (ثواني صحيحة) مش طول الملف.
void main() {
  group('الضغطة على الزرار', () {
    test('شغالة → وقف مؤقت مش إنهاء', () {
      expect(
        voiceTapAction(sameMessage: true, playing: true, paused: false),
        VoiceTapAction.pause,
      );
    });

    test('واقفة مؤقتًا → استكمال', () {
      expect(
        voiceTapAction(sameMessage: true, playing: false, paused: true),
        VoiceTapAction.resume,
      );
    });

    test('رسالة تانية → تشغيل جديد', () {
      expect(
        voiceTapAction(sameMessage: false, playing: true, paused: true),
        VoiceTapAction.play,
      );
    });

    test('وقفت من برّه (مكالمة) → تشغيل من الأول', () {
      expect(
        voiceTapAction(sameMessage: true, playing: false, paused: false),
        VoiceTapAction.play,
      );
    });
  });

  group('نهاية الشريط', () {
    test('طول الملف الحقيقي أطول من المخزّن: بناخد الحقيقي', () {
      // ملف 5.781 ث والـmetadata بتقول 5.
      expect(
        voicePlaybackEnd(
          real: const Duration(milliseconds: 5781),
          stored: const Duration(seconds: 5),
        ),
        const Duration(milliseconds: 5781),
      );
    });

    test('المشغل لسه ما عرفش الطول: بنرجع للمخزّن', () {
      expect(
        voicePlaybackEnd(real: null, stored: const Duration(seconds: 5)),
        const Duration(seconds: 5),
      );
    });

    test('الحقيقي أقصر: ما بنقصّش المقطع', () {
      expect(
        voicePlaybackEnd(
          real: const Duration(seconds: 4),
          stored: const Duration(seconds: 5),
        ),
        const Duration(seconds: 5),
      );
    });

    test('الساعة ما بتعلنش النهاية عند 5.0 والملف 5.781', () {
      final VoiceProgressClock clock = VoiceProgressClock();
      clock.start();
      // المشغل في حالة buffering وبيشغّل، والموضع الحقيقي 5.05.
      final Duration shown = clock.tick(
        real: const Duration(milliseconds: 5050),
        playing: true,
        state: ProcessingState.buffering,
        speed: 1,
        total: voicePlaybackEnd(
          real: const Duration(milliseconds: 5781),
          stored: const Duration(seconds: 5),
        ),
      );
      expect(shown, lessThan(const Duration(milliseconds: 5781)));
      expect(clock.reachedEnd, isFalse);
    });

    test('وبنفس السقف القديم (5.0) بتعلن النهاية بدري', () {
      final VoiceProgressClock clock = VoiceProgressClock();
      clock.start();
      clock.tick(
        real: const Duration(milliseconds: 5050),
        playing: true,
        state: ProcessingState.ready,
        speed: 1,
        total: const Duration(seconds: 5),
      );
      // ده العيب اللي المستخدم شافه: وقف عند 5.05 والملف 5.78.
      expect(clock.reachedEnd, isTrue);
    });
  });

  group('مدة الرسالة من الـmetadata', () {
    ChatMessage voiceMessage(Map<String, dynamic>? metadata) => ChatMessage(
          id: 'm1',
          chatId: 'c1',
          seq: 1,
          senderId: 'u1',
          content: '',
          createdAt: DateTime(2026, 12, 28),
          revision: 1,
          type: 'voice',
          metadata: metadata,
        );

    test('duration_ms أدق من الثواني', () {
      final ChatMessage m = voiceMessage(<String, dynamic>{
        'duration': 5.781,
        'duration_ms': 5781,
      });
      expect(m.voiceDuration, const Duration(milliseconds: 5781));
      // الفقاعة بتعرض 0:05 مش 0:06.
      expect(m.voiceSeconds, 5);
    });

    test('رسالة قديمة بالثواني الصحيحة بس', () {
      final ChatMessage m = voiceMessage(<String, dynamic>{'duration': 7});
      expect(m.voiceDuration, const Duration(seconds: 7));
      expect(m.voiceSeconds, 7);
    });

    test('كسر عشري من غير duration_ms', () {
      final ChatMessage m = voiceMessage(<String, dynamic>{'duration': 5.781});
      expect(m.voiceDuration, const Duration(milliseconds: 5781));
      expect(m.voiceSeconds, 5);
    });

    test('مفيش مدة', () {
      expect(voiceMessage(null).voiceDuration, Duration.zero);
      expect(voiceMessage(null).voiceSeconds, 0);
    });
  });
}
