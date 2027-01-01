import 'package:just_audio/just_audio.dart' show ProcessingState;

/// ساعة عرض تقدم الرسالة الصوتية.
///
/// ليه مش `positionStream` لوحده؟ لأن على الويب `just_audio_web` مابيبعتش
/// حدث موضع دوري: `timeupdate` بيتبعت للـAudioSourcePlayer بس ومابيعملش
/// broadcast، فالأحداث بتوصل عند التحميل والتحضير والتعثّر والنهاية فقط.
/// و`AudioPlayer.position` نفسه بيتجمّد لما `processingState` تخرج من
/// `ready`: بيرجّع آخر `updatePosition` زي ما هي. والستريم بيمرّر القيم
/// المتكررة بـ`distinct` فبيسكت خالص.
///
/// النتيجة اللي المستخدم شافها: الشريط بيقف في النص، وساعات ما بيتحركش.
///
/// فبنحسب اللي بيتعرض من مصدرين:
/// - الموضع الحقيقي من المشغل لما الحالة `ready` — ده المصدر الأدق.
/// - ساعة محلية بتزوّد الزمن من آخر رقم حقيقي لما المشغل يقول `buffering`
///   وهو فعلاً بيشغّل. الحالة دي على الويب بتفضل عالقة بعد تعثّر، لأن
///   الرجوع لـ`ready` بيحصل مع `canplaythrough` بس، وهو مابيتكررش في نص
///   التشغيل.
///
/// المؤشر ما بيرجعش لورا من نفسه: بيتقدّم بالساعة، وأي رقم حقيقي أعلى منه
/// بيتبنّى. الرجوع لورا بيحصل بس مع [start] و[seekTo] و[reset].
class VoiceProgressClock {
  VoiceProgressClock({DateTime Function()? now}) : _now = now ?? DateTime.now {
    _anchorAt = _now();
  }

  /// الساعة القابلة للحقن: الاختبار بيمشي الزمن من غير ما ينام.
  final DateTime Function() _now;

  Duration _shown = Duration.zero;

  /// آخر موضع حقيقي اتقرا من المشغل، ووقته.
  Duration _anchor = Duration.zero;
  late DateTime _anchorAt;

  /// المشغل وصل `ready` مرة واحدة على الأقل في التشغيل الحالي.
  ///
  /// قبل كده مفيش صوت شغال فعلاً (تحميل)، فالمؤشر لازم يقف على الأول بدل
  /// ما يمشي بالساعة ويسبق الصوت.
  bool _readySeen = false;

  bool _running = false;

  /// الشريط وصل آخر الرسالة؟
  ///
  /// **المشكلة اللي بيحلها:** الساعة بتزوّد الزمن لوحدها لما المشغل يفضل
  /// `buffering` وهو فعلاً بيشغّل. لو المشغل ما بعتش `completed` (وده
  /// بالظبط سيناريو الويب اللي الساعة دي موجودة عشانه)، المؤشر كان بيعدّي
  /// آخر الرسالة ويفضل ماشي، والزرار يفضل «شغّال» للأبد. المؤشر بيتقطع
  /// عند الطول الكلي، واللي بينادي بيعرف من [reachedEnd] إنه يقفل التشغيل.
  bool _atEnd = false;

  bool get reachedEnd => _atEnd;

  /// اللي بيتعرض دلوقتي على الشريط.
  Duration get shown => _shown;

  /// تشغيل جديد من الأول.
  void start() {
    _shown = Duration.zero;
    _anchor = Duration.zero;
    _anchorAt = _now();
    _readySeen = false;
    _running = true;
    _atEnd = false;
  }

  /// وقف التشغيل: المؤشر يرجع لأول الرسالة زي واتساب.
  void reset() {
    _shown = Duration.zero;
    _anchor = Duration.zero;
    _anchorAt = _now();
    _readySeen = false;
    _running = false;
    _atEnd = false;
  }

  /// تنقّل يدوي: المكان الجديد هو الأساس فورًا.
  void seekTo(Duration target) {
    _shown = target;
    _anchor = target;
    _anchorAt = _now();
    _atEnd = false;
    _readySeen = true;
  }

  /// نبضة واحدة. بترجع الموضع اللي بيتعرض بعدها.
  ///
  /// [real] هو `AudioPlayer.position` وقت النبضة، و[playing] حالته،
  /// و[state] آخر `processingState` وصلت من المشغل.
  Duration tick({
    required Duration real,
    required bool playing,
    required ProcessingState state,
    required double speed,
    Duration? total,
  }) {
    /// السقف: الشريط ما يعدّي طول الرسالة أبدًا.
    Duration capped(Duration value) {
      final Duration? end = total;
      if (end == null || end <= Duration.zero) return value;
      if (value >= end) {
        _atEnd = true;
        return end;
      }
      return value;
    }

    if (!_running) return _shown;
    final DateTime now = _now();
    if (state == ProcessingState.ready) {
      _readySeen = true;
      // الموضع الحقيقي مش دايمًا بيتحرك: `position` بيرجّع آخر
      // `updatePosition`، وعلى الويب `timeupdate` مش دوري. فلو الحالة فضلت
      // `ready` والموضع واقف، الاستبدال المباشر بيثبّت الشريط على رقم واحد
      // للأبد — «الشريط بيقف في النص».
      // القاعدة: نأخد **الأكبر** من الموضع الحقيقي والساعة المحلية.
      // الارتكاز بيتحرك بس لما الموضع يتقدّم فعلًا، وإلا الساعة كانت
      // بتتصفّر كل نبضة وما كانتش بتزوّد حاجة.
      if (real > _anchor || !playing) {
        _anchor = real;
        _anchorAt = now;
      }
      if (!playing) {
        _shown = real;
        return capped(_shown);
      }
      final Duration byClock = _anchor + now.difference(_anchorAt) * speed;
      _shown = byClock > real ? byClock : real;
      return capped(_shown);
    }
    if (!playing) {
      // واقف: بنثبّت على آخر رقم، ومش بننزل بيه لورا.
      if (real > _shown) _shown = real;
      return capped(_shown);
    }
    if (!_readySeen) {
      // لسه بيحمّل: مفيش صوت بعد، فالشريط واقف على الأول.
      return capped(_shown);
    }
    // المشغل بيقول مش `ready` وهو فعلاً بيشغّل: نمشي بالساعة من آخر رقم
    // حقيقي، وأي قراءة حقيقية تطلع أعلى منه بترجّعه لفوق.
    final Duration elapsed = now.difference(_anchorAt) * speed;
    final Duration extrapolated = _anchor + elapsed;
    if (extrapolated > _shown) _shown = extrapolated;
    if (real > _shown) {
      _shown = real;
      _anchor = real;
      _anchorAt = now;
    }
    return capped(_shown);
  }
}

/// نهاية الشريط: طول الملف الحقيقي من المشغل لو أطول من المخزّن.
///
/// السبب: المدة في الـmetadata كانت ثواني صحيحة (5 لملف 5.78 ث)، والسقف ده
/// كان بيوقف التشغيل عند 5.0 والملف لسه فيه 0.78 — «بيقف قبل الآخر بـ12%».
Duration voicePlaybackEnd({Duration? real, required Duration stored}) {
  if (real != null && real > Duration.zero && real > stored) return real;
  return stored;
}

/// قرار الضغطة على زرار الرسالة الصوتية.
enum VoiceTapAction { play, pause, resume }

/// الضغطة على نفس الرسالة وهي شغالة = وقف مؤقت مش إنهاء.
///
/// قبل كده كان بينادي `stopPlayback()` فبيرجّع الموضع صفر، والضغطة اللي
/// بعدها تبدأ من الأول — المستخدم شاف «إيقاف مؤقت» وهو مش موجود.
VoiceTapAction voiceTapAction({
  required bool sameMessage,
  required bool playing,
  required bool paused,
}) {
  if (!sameMessage) return VoiceTapAction.play;
  if (playing) return VoiceTapAction.pause;
  return paused ? VoiceTapAction.resume : VoiceTapAction.play;
}
