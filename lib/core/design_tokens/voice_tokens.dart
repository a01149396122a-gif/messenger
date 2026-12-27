/// كل رقم بصري أو زمني أو رياضي في نظام الرسائل الصوتية.
///
/// القاعدة: مفيش رقم سائب برّه الملف ده. أي شاشة أو رسم أو ماكينة حالة
/// بتاخد قيمها من هنا، فأي تعديل في إحساس التسجيل بيحصل في مكان واحد.
///
/// مفيش ألوان هنا: الألوان بتيجي من باليتة الشات (`AppChatColors`) زي أي
/// جزء تاني في الشاشة. التوكنز دي كانت فيها سيان وذهبي وأحمر موازيين
/// للباليتة، فالموجة طلعت زرقا في شاشة كلها أخضر.
abstract final class VoiceTokens {
  // ------------------------------------------------------ أبعاد ومسافات
  static const double micButtonSize = 50.0;
  static const double micActiveScale = 1.55;

  /// مسافة السحب اللي بتلغي التسجيل (من المايك ناحية داخل الشاشة).
  static const double cancelThresholdPx = 110.0;

  /// مسافة السحب لأعلى اللي بتثبّت التسجيل (lock).
  static const double lockThresholdPx = 88.0;

  /// أقل مدة تسجيل تتحوّل رسالة. الرقم ده هو اللي الخدمة بتقيس عليه
  /// (voice_service) والواجهة لازم تقرا منه، مش تحتفظ برقم تاني.
  ///
  /// ٧٠٠ مش ٦٠٠: الرقم ده موجود في الخدمة من قبل البريف، وتغييره بيغيّر
  /// إيه اللي بيتبعت فعلاً. مصدر واحد أحسن من رقمين يخالفوا بعض.
  static const int minRecordingMs = 700;

  /// سقف مدة التسجيل الواحد: ١٥ دقيقة.
  ///
  /// لما التسجيل يوصله، الماكينة بتوقّف نفسها وبتسيب القرار للمستخدم:
  /// يبعت أو يلغي. مش بتبعت لوحدها ومش بتمسح صوته.
  static const int maxRecordingMs = 15 * 60 * 1000;

  /// أقل حركة لازم تتحركها الإصبع قبل ما نعتبرها سحب في اتجاه معيّن.
  /// تحتها بنسيب الاتجاه «مفتوح»، فالميل البسيط مش بيفعّل إلغاء بالغلط.
  static const double axisCommitPx = 18.0;

  static const double lockPillWidth = 50.0;
  static const double lockPillHeight = 112.0;
  static const double barRadiusPx = 28.0;
  static const double replyThresholdPx = 64.0;
  static const double replyMaxDragPx = 96.0;
  static const double replyTailFactor = 0.25;
  static const double touchPaddingPx = 8.0;
  static const double iconSizeSm = 16.0;
  static const double iconSizeMd = 22.0;
  static const double iconSizeLg = 26.0;
  static const double ringStrokeWidth = 2.6;
  static const double ringGapRadians = 0.14;
  static const double presenceDotSize = 11.0;
  static const double presenceDotBorder = 2.0;

  // ------------------------------------------------ ثوابت الموجة (ECG/Bars)
  /// عدد الأعمدة الحية اللي بتترسم أثناء التسجيل.
  static const int maxLiveBars = 46;

  /// عدد النقط اللي بتتحفظ مع الرسالة في Supabase (48 بايت).
  static const int persistedBars = 48;

  static const double minBarHeightPx = 3.0;
  static const double maxBarHeightPx = 30.0;
  static const double barWidthPx = 2.6;
  static const double barGapPx = 2.2;
  static const double barCornerRadius = 2.0;

  /// أرضية الضوضاء: صوت الغرفة الهادئة حوالي -50 dBFS، وتحتها صمت.
  static const double dbFloor = -50.0;

  /// سقف الكلام العالي: -5 dBFS.
  static const double dbCeiling = -5.0;

  /// منحنى الإدراك البشري: الهمس يبان حيّ والصريخ ما يخبطش السقف.
  static const double amplitudeGamma = 0.72;

  /// تنعيم الهجوم: الخط «بيقفز» مع الحرف فورًا.
  static const double attackAlpha = 0.65;

  /// تنعيم الهبوط: رجوع ناعم لخط الصمت من غير رعشة.
  static const double releaseAlpha = 0.25;

  /// خلط الضغط: 70% ذروة + 30% متوسط (مخارج الحروف تفضل واضحة).
  static const double peakBlendWeight = 0.70;
  static const double meanBlendWeight = 0.30;

  /// القيمة اللي عندها التلوين التحذيري في الإلغاء بيبدأ، والهزة النصية.
  static const double cancelTintStart = 0.60;
  static const double hapticMidProgress = 0.50;

  // ---------------------------------------------- حدود التصدير المُكمَّم
  /// أعلى قيمة في الموجة المحفوظة (النقط بتتحفظ 0..100).
  static const int waveformQuantumMax = 100;

  /// نفس السقف كـ double، عشان التحويل ما يحتاجش رقم مكتوب في المحرك.
  static const double waveformQuantumScale = 100.0;

  /// أقل حجم ملف نعتبره تسجيل حقيقي (صفر بايت = فشل تسجيل).
  /// أقل حجم ملف مقبول كتسجيل صوتي.
  ///
  /// كان ١ بايت: أي ملف فاضي أو رأس بس (٤٠–٣٠٠ بايت) كان بيعدّي ويتبعت
  /// كرسالة صوتية فاضية. `VoiceService` كان بيقارن بـ١٠٢٤ بنفسه — رقمين
  /// مختلفين لنفس القاعدة، والفاعل كان الأصغر. بقى رقم واحد هنا، والخدمة
  /// بتقرا منه.
  static const int minVoiceFileBytes = 1024;

  // ------------------------------------------------------- التوقيتات
  /// نافذة التمييز بين نقرة سريعة وتسجيل مقصود.
  static const int armingDelayMs = 130;

  /// أقل فرق بين طلبين تنقّل أثناء السحب على الموجة.
  ///
  /// السحب بيبعت أحداث أكتر من ٦٠ في الثانية؛ من غير الحد ده بنطلب
  /// `seekTo` لكل بكسل، والصوت بيتقطّع بدل ما يتنقل.
  static const int seekThrottleMs = 120;

  /// كل قد إيه بنسأل المسجل عن شدة الصوت.
  static const int sampleIntervalMs = 55;

  static const int blinkCycleMs = 900;
  static const int springReturnMs = 240;
  static const int pulseCycleMs = 1600;

  // ------------------------------------------------- جودة التسجيل
  static const int voiceSampleRateHz = 16000;
  static const int voiceBitrateLowBps = 24000;
  static const int voiceBitrateHighBps = 48000;
}
