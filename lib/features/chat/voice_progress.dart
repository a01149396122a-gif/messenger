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

  /// اللي بيتعرض دلوقتي على الشريط.
  Duration get shown => _shown;

  /// تشغيل جديد من الأول.
  void start() {
    _shown = Duration.zero;
    _anchor = Duration.zero;
    _anchorAt = _now();
    _readySeen = false;
    _running = true;
  }

  /// وقف التشغيل: المؤشر يرجع لأول الرسالة زي واتساب.
  void reset() {
    _shown = Duration.zero;
    _anchor = Duration.zero;
    _anchorAt = _now();
    _readySeen = false;
    _running = false;
  }

  /// تنقّل يدوي: المكان الجديد هو الأساس فورًا.
  void seekTo(Duration target) {
    _shown = target;
    _anchor = target;
    _anchorAt = _now();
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
  }) {
    if (!_running) return _shown;
    final DateTime now = _now();
    if (state == ProcessingState.ready) {
      _readySeen = true;
      _anchor = real;
      _anchorAt = now;
      _shown = real;
      return _shown;
    }
    if (!playing) {
      // واقف: بنثبّت على آخر رقم، ومش بننزل بيه لورا.
      if (real > _shown) _shown = real;
      return _shown;
    }
    if (!_readySeen) {
      // لسه بيحمّل: مفيش صوت بعد، فالشريط واقف على الأول.
      return _shown;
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
    return _shown;
  }
}
