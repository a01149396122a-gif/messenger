/// مفاتيح التشغيل الآمنة (Kill Switches).
///
/// كل ميزة جديدة بتقعد ورا مفتاح هنا، عشان لو طلعت مشكلة في إصدار نقدر
/// نقفلها في ثانية من غير ما نلمس الشاشات ولا نكسر الاختبارات القايمة.
///
/// القاعدة: المفتاح **ثابت وقت البناء** (`const bool`)، فالكود اللي جوّاه
/// بيتشال بالكامل لما يبقى `false` (dead code elimination) — مفيش أي تكلفة
/// على الأداء ولا فرع بيتنفّذ كل فريم.
///
/// ممنوع أي شاشة تقرا قيمة الميزة من مكان تاني: المفتاح ده هو المصدر
/// الوحيد، ولو الميزة اتقفلت الشاشة لازم ترجع للسلوك القديم بالكامل.
abstract final class FeatureFlags {
  /// قفل وإيقاف مؤقت للتسجيل الصوتي (ماكينة الحالات السبع).
  static const bool voiceLockAndPause = true;

  /// الموجة الحية اللي بترسم مع الصوت (ECG) أثناء التسجيل.
  static const bool liveEcgWaveform = true;

  /// سحب المؤشر جوه الفقاعة للتنقل في التسجيل.
  static const bool waveformScrubbing = true;

  /// السحب للرد على الرسالة.
  static const bool swipeToReply = true;

  /// الإشعارات الديناميكية جوّه التطبيق (بوب-أب مع رد مباشر).
  static const bool dynamicInAppNotifications = true;

  /// بث «بيكتب» و«بيسجل» على Realtime.
  static const bool typingBroadcast = true;

  /// حلقة الحالة المقسّمة (Stories) بدل الحلقة الواحدة.
  static const bool storySegmentedRing = true;
}
