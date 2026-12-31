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

  /// بيقرا الأداء الفعلي ويظبط المستوى.
  ///
  /// بيتنادى بعد ما التطبيق يشتغل شوية — مش في أول إقلاع، لأن أول
  /// ثانية دايمًا بطيئة (تحميل الخطوط والكاش) ومش مقياس عادل.
  ///
  /// بيرجع المستوى اللي استقر عليه عشان اللي بينادي يقدر يسجّله.
  static Future<FxLevel> applyPerf() async {
    try {
      final int? frame = await PerfLog.average('frame_ms');
      if (frame == null) return level.value;
      if (frame >= _verySlowFrameMs) {
        level.value = FxLevel.off;
      } else if (frame >= _slowFrameMs) {
        level.value = FxLevel.balanced;
      } else if (level.value == FxLevel.off) {
        // الجهاز اتحسّن (سخّن أو قفل تطبيقات): نرجّعه لـbalanced،
        // ومش لـfull — الرجوع الكامل محتاج قرار من المستخدم.
        level.value = FxLevel.balanced;
      }
      return level.value;
    } catch (_) {
      // مفيش قياس متاح: نسيب المستوى زي ما هو بدل ما نخمّن.
      return level.value;
    }
  }

  /// المستخدم بيقدر يثبّت المستوى بنفسه؛ الاختيار ده بيكسب على القياس.
  static void set(FxLevel value) => level.value = value;

  /// اختصار: هل نرسم الحركة؟
  static bool get enabled => level.value != FxLevel.off;

  /// اختصار: هل نسمح بالحركة المستمرة (توهج/تنفّس)؟
  static bool get continuous => level.value == FxLevel.full;

  @visibleForTesting
  static void reset() => level.value = FxLevel.balanced;
}
