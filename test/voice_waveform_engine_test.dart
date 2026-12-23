import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/design_tokens/voice_tokens.dart';
import 'package:messenger/features/chat/voice/waveform_engine.dart';

/// محرّك الموجة: بوابة ضوضاء -50..-5 dBFS، أس 0.72، تنعيم هجوم 0.65
/// وهبوط 0.25، وضغط التسجيل كله في 48 رقم صحيح 0..100.
void main() {
  group('بوابة الضوضاء والمنحنى', () {
    test('تحت الأرضية = صمت', () {
      expect(WaveformEngine.shapedAmplitude(-160), 0.0);
      expect(WaveformEngine.shapedAmplitude(VoiceTokens.dbFloor), 0.0);
      expect(WaveformEngine.shapedAmplitude(-80), 0.0);
    });

    test('السقف = 1 وأي حاجة أعلى بتتقص عليه', () {
      expect(WaveformEngine.shapedAmplitude(VoiceTokens.dbCeiling), 1.0);
      expect(WaveformEngine.shapedAmplitude(0), 1.0);
    });

    test('النص بيرفع القيمة بأس 0.72 مش خط مستقيم', () {
      final mid = WaveformEngine.shapedAmplitude(-27.5);
      expect(mid, closeTo(math.pow(0.5, VoiceTokens.amplitudeGamma), 1e-9));
      // الخط المستقيم كان هيدي 0.5، والمنحنى بيرفع الهمس لفوق.
      expect(mid, greaterThan(0.5));
      expect(mid, lessThan(1.0));
    });

    test('NaN و Infinity = صمت، مش أعلى صوت', () {
      expect(WaveformEngine.shapedAmplitude(double.nan), 0.0);
      expect(WaveformEngine.shapedAmplitude(double.infinity), 0.0);
      expect(WaveformEngine.shapedAmplitude(double.negativeInfinity), 0.0);
    });
  });

  group('تنعيم الهجوم والهبوط (EMA)', () {
    test('الهجوم بيقفز بـ alpha 0.65', () {
      final engine = WaveformEngine();
      engine.pushDbFs(VoiceTokens.dbCeiling);
      expect(engine.liveSamples.value.last, closeTo(0.65, 1e-9));
      engine.dispose();
    });

    test('الهبوط ناعم بـ alpha 0.25', () {
      final engine = WaveformEngine();
      engine.pushDbFs(VoiceTokens.dbCeiling); // 0.65
      engine.pushDbFs(VoiceTokens.dbFloor); // 0.65 * 0.75
      expect(engine.liveSamples.value.last, closeTo(0.4875, 1e-9));
      engine.dispose();
    });

    test('السكوت الطويل بيرجع لصفر', () {
      final engine = WaveformEngine();
      engine.pushDbFs(VoiceTokens.dbCeiling);
      for (var i = 0; i < 60; i++) {
        engine.pushDbFs(-160);
      }
      expect(engine.liveSamples.value.last, lessThan(0.01));
      engine.dispose();
    });

    test('الهجوم أسرع من الهبوط لنفس المسافة', () {
      final engine = WaveformEngine();
      engine.pushDbFs(VoiceTokens.dbCeiling);
      final attack = engine.liveSamples.value.last;
      engine.reset();
      engine.pushDbFs(VoiceTokens.dbCeiling);
      engine.pushDbFs(VoiceTokens.dbFloor);
      final releaseDrop = 1.0 - engine.liveSamples.value.last;
      expect(attack, greaterThan(releaseDrop));
      engine.dispose();
    });
  });

  group('النافذة الحية', () {
    test('دايمًا 46 عمود وآخر عيّنة على اليمين', () {
      final engine = WaveformEngine();
      for (var i = 0; i < 60; i++) {
        engine.pushDbFs(-20);
      }
      expect(engine.liveSamples.value.length, VoiceTokens.maxLiveBars);
      expect(engine.liveSamples.value.last, greaterThan(0));
      engine.dispose();
    });

    test('reset بيرجّع النافذة لصفر', () {
      final engine = WaveformEngine();
      engine.pushDbFs(VoiceTokens.dbCeiling);
      engine.reset();
      expect(engine.sampleCount, 0);
      expect(engine.liveSamples.value.every((v) => v == 0), isTrue);
      engine.dispose();
    });

    test('بعد dispose مفيش رمي ولا تحديث', () {
      final engine = WaveformEngine();
      engine.dispose();
      expect(() => engine.pushDbFs(-10), returnsNormally);
      expect(engine.exportQuantized().length, VoiceTokens.persistedBars);
    });
  });

  group('التصدير المُكمَّم لـ 48 نقطة', () {
    test('تسجيل فاضي = 48 صفر', () {
      final engine = WaveformEngine();
      final quantized = engine.exportQuantized();
      expect(quantized.length, VoiceTokens.persistedBars);
      expect(quantized.every((v) => v == 0), isTrue);
      engine.dispose();
    });

    test('عيّنات فيها NaN = 48 قيمة في المدى', () {
      final engine = WaveformEngine();
      engine.pushDbFs(double.nan);
      engine.pushDbFs(double.infinity);
      engine.pushDbFs(-27.5);
      final quantized = engine.exportQuantized();
      expect(quantized.length, VoiceTokens.persistedBars);
      expect(
          quantized.every((v) => v >= 0 && v <= VoiceTokens.waveformQuantumMax),
          isTrue);
      engine.dispose();
    });

    test('صمت كامل = 0 وصريخ = 100', () {
      final engine = WaveformEngine();
      for (var i = 0; i < 200; i++) {
        engine.pushDbFs(-160);
      }
      expect(engine.exportQuantized().every((v) => v == 0), isTrue);

      final loud = WaveformEngine();
      for (var i = 0; i < 200; i++) {
        loud.pushDbFs(0);
      }
      final loudQuantized = loud.exportQuantized();
      // أول الأعمدة بتبدأ من تنعيم الهجوم (0.65) وبتوصل للسقف، فآخر عمود 100
      // والباقي قريب من السقف مش فوقه.
      expect(loudQuantized.last, 100);
      expect(loudQuantized.every((v) => v >= 95), isTrue);
      engine.dispose();
      loud.dispose();
    });

    test('عيّنة واحدة عالية = 48 قيمة بعد تنعيم الهجوم', () {
      final engine = WaveformEngine();
      engine.pushDbFs(0);
      // عيّنة واحدة بتمر بتنعيم الهجوم (0.65) قبل التصدير.
      expect(engine.exportQuantized(), List<int>.filled(48, 65));
      engine.dispose();
    });

    test('الطول بالظبط 48 مهما كان عدد العيّنات', () {
      for (final count in <int>[1, 7, 47, 48, 49, 480, 5000]) {
        final engine = WaveformEngine();
        for (var i = 0; i < count; i++) {
          engine.pushDbFs(-30 + (i % 10));
        }
        final quantized = engine.exportQuantized();
        expect(quantized.length, VoiceTokens.persistedBars,
            reason: 'count=$count');
        expect(
          quantized.every((v) => v >= 0 && v <= VoiceTokens.waveformQuantumMax),
          isTrue,
          reason: 'count=$count',
        );
        engine.dispose();
      }
    });

    test('الذروة بتغلب المتوسط في الضغط', () {
      // نص الجزء صامت ونصه عالي: الذروة (70%) لازم تبان مش متوسط 50%.
      final source = <double>[1.0, 1.0, 0.0, 0.0];
      final out = WaveformEngine.resample(source, 1);
      expect(out.single, closeTo(0.7 * 1.0 + 0.3 * 0.5, 1e-9));
    });
  });

  group('فك الترميز للعرض', () {
    test('بيرجع نفس عدد النقط بنسب 0..1', () {
      final decoded = WaveformEngine.decodeQuantized(<int>[0, 50, 100]);
      expect(decoded, <double>[0.0, 0.5, 1.0]);
    });

    test('قيم بره المدى بتتقص', () {
      final decoded = WaveformEngine.decodeQuantized(<int>[-20, 500]);
      expect(decoded, <double>[0.0, 1.0]);
    });

    test('قايمة فاضية = 48 صفر', () {
      expect(
        WaveformEngine.decodeQuantized(const <int>[]).length,
        VoiceTokens.persistedBars,
      );
    });
  });
}
