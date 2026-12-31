import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/perf_log.dart';

/// مستوى المؤثرات البصرية — الصمّام اللي كل الحركة بتعدّي من عليه.
///
/// الفكرة: الحركة حلوة بس بتاكل فريمات. بدل ما كل ودجت يقرر لوحده،
/// كلهم بيقروا من هنا، ومكان واحد بيقرر يخفّف.
enum FxLevel {
  /// مفيش حركة خالص: الودجت بترسم الحالة النهائية على طول.
  /// ده اللي بيشتغل لو الجهاز تعبان أو المستخدم طلب تقليل الحركة.
  off,

  /// الافتراضي: حركة موجودة، بس على أساس واحد بس ومابتتكررش.
  balanced,

  /// الحركة الكاملة: توهج مستمر وحواف بتتنفس.
  full,
}

/// المتحكم في [FxLevel].
///
/// `balanced` هو الافتراضي عن قصد: `full` على جهاز ضعيف بيبقى أوحش من
/// مفيش حركة أصلًا، و`off` بيخلي الشكل يبان ساكن. الافتراضي لازم يبقى
/// الحالة اللي تنفع لأغلب الناس على أغلب الأجهزة.
class Fx {
  Fx._();

  /// المستوى الحالي. أي ودجت عايز يتحدّث لما يتغيّر يسمع هنا.
  static final ValueNotifier<FxLevel> level =
      ValueNotifier<FxLevel>(FxLevel.balanced);

  /// متوسط الفريم اللي فوقه بنخفّف. ٢٨ مللي ≈ أقل من ٣٦ إطار/ث.
  static const int _slowFrameMs = 28;

  /// متوسط الفريم اللي فوقه بنطفي الحركة خالص. ٤٠ مللي = ٢٥ إطار/ث.
  static const int _verySlowFrameMs = 40;

  /// عدد القياسات البطيئة **الورا بعض** اللي بعدها بننزل مستوى.
  static const int _consecutiveNeeded = 3;

  /// أو: عدد القياسات البطيئة في آخر [_window] بغض النظر عن الترتيب.
  static const int _inWindowNeeded = 5;
  static const Duration _window = Duration(seconds: 10);

  static int _consecutiveSlow = 0;
  static final List<DateTime> _slowHits = <DateTime>[];

  /// بيقرا الأداء الفعلي ويظبط المستوى.
  ///
  /// بيتنادى بعد ما التطبيق يشتغل شوية — مش في أول إقلاع، لأن أول
  /// ثانية دايمًا بطيئة (تحميل الخطوط والكاش) ومش مقياس عادل.
  ///
  /// **التدهور محتاج دليل متكرر، مش قياس واحد:** إطار بطيء واحد
  /// (إشعار، جدولة نظام، تجميع) مش معناه إن الجهاز تعبان. بننزل
  /// بس لو [\_consecutiveNeeded] قياسات ورا بعض، أو [\_inWindowNeeded]
  /// في آخر [\_window].
  static Future<FxLevel> applyPerf({@visibleForTesting int? frameOverride}) async {
    try {
      final int? frame = frameOverride ?? await PerfLog.average('frame_ms');
      if (frame == null) return level.value;

      final DateTime now = DateTime.now();
      _slowHits.removeWhere(
          (DateTime t) => now.difference(t) > _window);

      if (frame >= _slowFrameMs) {
        _consecutiveSlow++;
        _slowHits.add(now);
      } else {
        _consecutiveSlow = 0;
      }

      final bool enoughEvidence = _consecutiveSlow >= _consecutiveNeeded ||
          _slowHits.length >= _inWindowNeeded;

      if (frame >= _verySlowFrameMs && enoughEvidence) {
        _move(FxLevel.off, frame);
      } else if (frame >= _slowFrameMs && enoughEvidence) {
        _move(FxLevel.balanced, frame);
      } else if (level.value == FxLevel.off && frame < _slowFrameMs) {
        // الجهاز اتحسّن (سخّن أو قفل تطبيقات): نرجّعه لـbalanced،
        // ومش لـfull — الرجوع الكامل محتاج قرار من المستخدم.
        _move(FxLevel.balanced, frame);
      }
      return level.value;
    } catch (_) {
      // مفيش قياس متاح: نسيب المستوى زي ما هو بدل ما نخمّن.
      return level.value;
    }
  }

  /// بينقل المستوى ويسجّل النقلة في PerfLog.
  ///
  /// التسجيل مش رفاهية: من غيره التدهور بيحصل والتطبيق بيبان «ساكن»
  /// ومحدش يعرف ليه.
  static void _move(FxLevel next, int frameMs) {
    if (next == level.value) return;
    final FxLevel from = level.value;
    level.value = next;
    _consecutiveSlow = 0;
    _slowHits.clear();
    // الاسم بيقول الاتجاه، والرقم بيقول متوسط الفريم وقتها.
    unawaited(PerfLog.record('fx_${from.name}_to_${next.name}', frameMs));
  }

  /// المستخدم بيقدر يثبّت المستوى بنفسه؛ الاختيار ده بيكسب على القياس.
  static void set(FxLevel value) => level.value = value;

  /// اختصار: هل نرسم الحركة؟
  static bool get enabled => level.value != FxLevel.off;

  /// اختصار: هل نسمح بالحركة المستمرة (توهج/تنفّس)؟
  static bool get continuous => level.value == FxLevel.full;

  @visibleForTesting
  static void reset() {
    level.value = FxLevel.balanced;
    _consecutiveSlow = 0;
    _slowHits.clear();
  }
}
