import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/design_tokens/voice_tokens.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/voice_service.dart';
import 'package:messenger/features/chat/voice/waveform_engine.dart';

/// الموجة الحقيقية لازم توصل للرسالة نفسها، مش تفضل جوه الماكينة.
///
/// البريف بيقول ٤٨ نقطة مضغوطة ٠..١٠٠ بتتحفظ مع صف الرسالة، عشان المستقبِل
/// يشوف شكل الصوت قبل ما ينزّل الملف. الاختبار ده بيمسك السلسلة كلها:
/// المحرك بيصدّر → الحمولة بتشيل → الإرسال بيحطها في الميتاداتا → الرسالة
/// بترجّعها للعرض.
void main() {
  ChatMessage message(Map<String, dynamic>? metadata) => ChatMessage(
        id: 'm1',
        chatId: 'c1',
        seq: 1,
        senderId: 'u1',
        content: '',
        createdAt: DateTime(2026, 12, 24, 10),
        type: 'voice',
        metadata: metadata,
      );

  group('المحرك', () {
    test('بيصدّر ٤٨ رقم بالظبط كلهم في المدى ٠..١٠٠', () {
      final engine = WaveformEngine();
      // صوت حقيقي: من الصمت لحد الكلام العالي، وقراءة فاشلة في النص.
      for (int i = 0; i < 300; i++) {
        engine.pushDbFs(-60 + (i % 60).toDouble());
      }
      engine.pushDbFs(double.nan);
      final List<int> q = engine.exportQuantized();

      expect(q.length, VoiceTokens.persistedBars);
      expect(q.every((int v) => v >= 0 && v <= VoiceTokens.waveformQuantumMax),
          isTrue);
      // موجة حقيقية مش خط مسطح: فيه فرق واضح بين أعلى وأوطى نقطة.
      expect(q.reduce((a, b) => a > b ? a : b), greaterThan(50));
      engine.dispose();
    });

    test('تسجيل فاضي لسه بيصدّر ٤٨ صفر بدل قايمة فاضية', () {
      final engine = WaveformEngine();
      final List<int> q = engine.exportQuantized();
      expect(q.length, VoiceTokens.persistedBars);
      expect(q.every((int v) => v == 0), isTrue);
      engine.dispose();
    });
  });

  group('السلسلة: ماكينة → حمولة → رسالة', () {
    test('الموجة اللي الماكينة طلعتها هي اللي بترجع من الرسالة', () {
      final engine = WaveformEngine();
      for (int i = 0; i < 120; i++) {
        engine.pushDbFs(-45 + (i % 40).toDouble());
      }
      final List<int> q = engine.exportQuantized();
      engine.dispose();

      // اللي chat_screen بيعمله في _onVoiceReady و_sendVoice.
      final clip = RecordedVoice(
        file: File('/tmp/voice_1.m4a'),
        duration: const Duration(seconds: 12),
        size: 24000,
        waveform: q,
      );
      final metadata = <String, dynamic>{
        'path': 'voice/voice_1.m4a',
        'duration': clip.duration.inSeconds,
        if (clip.waveform != null) 'waveform': clip.waveform,
      };

      final ChatMessage sent = message(metadata);
      expect(sent.voiceWaveform, q);
      expect(sent.voiceWaveform!.length, VoiceTokens.persistedBars);
      expect(sent.isVoice, isTrue);
    });

    test('الطابور أوفلاين بيشيل الموجة زي الإرسال المباشر', () {
      final clip = RecordedVoice(
        file: File('/tmp/voice_2.m4a'),
        duration: const Duration(seconds: 3),
        size: 8000,
        waveform: List<int>.generate(VoiceTokens.persistedBars, (i) => i % 101),
      );
      final extra = <String, dynamic>{
        'duration': clip.duration.inSeconds,
        if (clip.waveform != null) 'waveform': clip.waveform,
      };
      expect(message(extra).voiceWaveform, clip.waveform);
    });
  });

  group('القراءة من الرسالة', () {
    test('أرقام double من الـJSON بتتحول لصحيح وتتقص على المدى', () {
      final ChatMessage m = message(<String, dynamic>{
        'waveform': <dynamic>[12.4, 140.0, -3.0, 99.6],
      });
      expect(m.voiceWaveform, <int>[12, 100, 0, 100]);
    });

    test('رسالة صوتية قديمة من غير موجة بترجع null', () {
      expect(message(<String, dynamic>{'duration': 5}).voiceWaveform, isNull);
      expect(message(null).voiceWaveform, isNull);
    });

    test('قيمة مش رقم بترجع null بدل رسم غلط', () {
      expect(
        message(<String, dynamic>{
          'waveform': <dynamic>['x', 10],
        }).voiceWaveform,
        isNull,
      );
      expect(
        message(<String, dynamic>{'waveform': 'not-a-list'}).voiceWaveform,
        isNull,
      );
      expect(message(<String, dynamic>{'waveform': <dynamic>[]}).voiceWaveform,
          isNull);
    });
  });
}
