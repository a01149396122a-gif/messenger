import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/design_tokens/voice_tokens.dart';

/// محرّك الموجة: من قراءة الميكروفون الحقيقية (dBFS) لخط «رسم قلب» ناعم،
/// وبعدين ضغط التسجيل كله في 48 رقم صحيح يتحفظوا مع الرسالة.
///
/// كل الأرقام جاية من [VoiceTokens] — مفيش Random هنا ولا رقم مكتوب في
/// الملف، فالخط بيتحرك مع نبرة الصوت الحقيقية وبيسكت لما المستخدم يسكت.
class WaveformEngine {
  WaveformEngine({
    this.maxLiveBars = VoiceTokens.maxLiveBars,
    this.persistedBars = VoiceTokens.persistedBars,
  }) : liveSamples = ValueNotifier<List<double>>(
          List<double>.filled(maxLiveBars, 0.0, growable: false),
        );

  /// عدد الأعمدة الحية المعروضة.
  final int maxLiveBars;

  /// عدد النقط اللي بتتصدّر للرسالة.
  final int persistedBars;

  /// آخر [maxLiveBars] نقطة بعد التنعيم، جاهزة للرسم.
  ///
  /// الرسم بيتعمل بـ`CustomPainter(repaint: liveSamples)`، فمفيش `setState`
  /// على الشات مع كل عيّنة صوت.
  final ValueNotifier<List<double>> liveSamples;

  final List<double> _history = <double>[];
  double _smoothed = 0.0;
  bool _disposed = false;

  /// عدد العيّنات اللي اتسجلت من أول التسجيل.
  int get sampleCount => _history.length;

  void reset() {
    _history.clear();
    _smoothed = 0.0;
    if (!_disposed) {
      liveSamples.value =
          List<double>.filled(maxLiveBars, 0.0, growable: false);
    }
  }

  /// تحويل قراءة الميكروفون الخام إلى نقطة 0..1.
  ///
  /// 1. تقصير على المدى المسموع: من [VoiceTokens.dbFloor] (صمت الغرفة)
  ///    لـ [VoiceTokens.dbCeiling] (كلام عالي).
  /// 2. رفع القيمة لأس [VoiceTokens.amplitudeGamma] عشان الهمس يبان حيّ
  ///    والصريخ ما يخبطش السقف.
  ///
  /// NaN و Infinity (قراءة فاشلة من المكتبة) بتتعامل كصمت، مش كأعلى صوت.
  static double shapedAmplitude(double rawDbFs) {
    final safeDb = (rawDbFs.isNaN || rawDbFs.isInfinite)
        ? VoiceTokens.dbFloor
        : rawDbFs.clamp(VoiceTokens.dbFloor, VoiceTokens.dbCeiling);

    final linear = (safeDb - VoiceTokens.dbFloor) /
        (VoiceTokens.dbCeiling - VoiceTokens.dbFloor);
    return math
        .pow(linear, VoiceTokens.amplitudeGamma)
        .toDouble()
        .clamp(0.0, 1.0);
  }

  /// تسجيل عيّنة جديدة: تقصير + منحنى + تنعيم هجوم/هبوط.
  void pushDbFs(double rawDbFs) {
    if (_disposed) return;

    final shaped = shapedAmplitude(rawDbFs);

    // الهجوم سريع (الخط بيقفز مع الحرف) والهبوط ناعم (رجوع زي رسم القلب).
    final alpha =
        shaped > _smoothed ? VoiceTokens.attackAlpha : VoiceTokens.releaseAlpha;
    _smoothed = (_smoothed + (shaped - _smoothed) * alpha).clamp(0.0, 1.0);

    _history.add(_smoothed);
    _publishWindow();
  }

  void _publishWindow() {
    if (_disposed) return;
    final nextWindow = List<double>.filled(maxLiveBars, 0.0, growable: false);
    final start = math.max(0, _history.length - maxLiveBars);
    final copyLen = _history.length - start;
    final offset = maxLiveBars - copyLen;
    for (var i = 0; i < copyLen; i++) {
      nextWindow[offset + i] = _history[start + i];
    }
    liveSamples.value = nextWindow;
  }

  /// تصدير الموجة كأرقام صحيحة 0..100 لحفظها مع صف الرسالة.
  ///
  /// بيرجع دايمًا [persistedBars] قيمة بالظبط، حتى لو التسجيل فاضي أو فيه
  /// قراءة NaN — المستقبِل بيعرض شكل الموجة قبل ما ينزّل الملف.
  List<int> exportQuantized() {
    final resampled = resample(_history, persistedBars);
    return resampled
        .map((v) => (v * VoiceTokens.waveformQuantumScale)
            .round()
            .clamp(0, VoiceTokens.waveformQuantumMax))
        .toList(growable: false);
  }

  /// فك الموجة عند العرض في فقاعة الرسالة.
  static List<double> decodeQuantized(List<int> quantized) {
    if (quantized.isEmpty) {
      return List<double>.filled(VoiceTokens.persistedBars, 0.0);
    }
    return quantized
        .map((v) =>
            v.clamp(0, VoiceTokens.waveformQuantumMax) /
            VoiceTokens.waveformQuantumScale)
        .toList(growable: false);
  }

  /// ضغط أي عدد عيّنات لـ [targetCount] نقطة.
  ///
  /// كل نقطة = 70% أعلى قيمة في الجزء بتاعها + 30% متوسطه، فالذروة (مخارج
  /// الحروف) بتفضل باينة بدل ما تتسوّى مع المتوسط.
  static List<double> resample(List<double> source, int targetCount) {
    if (targetCount <= 0) return const <double>[];
    if (source.isEmpty) {
      return List<double>.filled(targetCount, 0.0, growable: false);
    }
    if (source.length == 1) {
      return List<double>.filled(
        targetCount,
        source.first.clamp(0.0, 1.0),
        growable: false,
      );
    }

    final result = List<double>.filled(targetCount, 0.0, growable: false);
    final bucketSize = source.length / targetCount;

    for (var i = 0; i < targetCount; i++) {
      final start = (i * bucketSize).floor();
      final end = math.min(source.length, ((i + 1) * bucketSize).ceil());
      if (end <= start) {
        result[i] = source[start.clamp(0, source.length - 1)].clamp(0.0, 1.0);
        continue;
      }

      var peak = 0.0;
      var sum = 0.0;
      for (var j = start; j < end; j++) {
        final v = source[j].clamp(0.0, 1.0);
        if (v > peak) peak = v;
        sum += v;
      }
      final mean = sum / (end - start);
      result[i] = (peak * VoiceTokens.peakBlendWeight +
              mean * VoiceTokens.meanBlendWeight)
          .clamp(0.0, 1.0);
    }
    return result;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    liveSamples.dispose();
  }
}
