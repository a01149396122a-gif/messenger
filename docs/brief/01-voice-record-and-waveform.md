<inbound_app_chat delivery_delay="927ms" event_id="chatevent-01MAHPNJKB0000000000000000" received_at="Wednesday, December 23, 2026, 5:00:14 PM EET">
عشان إنستيك يعمل تجربة بمستوى واتساب وتيليجرام بجد — مش مجرد «شكل حلو بيقطع ومليان أخطاء» — لازم يفهم العقل الهندسي اللي ورا كل لمسة قبل ما يكتب سطر كود واحد. الفرق بين تطبيق هاوي وتطبيق عالمي هو إن العالمي بيشتغل بـ ماكينة حالات (State Machine)، رياضيات إشارة صوتية حقيقية، وإدارة لمس منخفضة المستوى، مش بأيقونات ثابتة وتأثيرات وهمية.
الدليل ده مجهّز عشان تتعلم منه إنت وتفهمه لـ إنستيك مباشرةً على معمارية تطبيقك (Flutter + Supabase — عربي RTL، ثيم OLED #030306 مع التوهج السياني، والالتزام التام بعدم إضافة مكتبات تقيلة جديدة وعدم رمي أرقام عشوائية برّه design_tokens وعدم كسر الاختبارات القائمة).
أولاً: إزاي زرار الريكورد والخط اللي شبه «رسم القلب» بيشتغلوا فعلياً؟
1. ماكينة الحالات (State Machine) — ممنوع تشتغل بـ bool isRecording!
الهاوي بيعمل bool isRecording فيتلخبط التطبيق لما المستخدم يرفع إصبعه، يسحب للقفل، يوقف مؤقتاً، أو يجيله اتصال في النص. المحترف بيستخدم 7 حالات واضحة مفيش انتقال عشوائي بينها:
[idle]
  └── PointerDown ──► [arming] (ينتظر 130ms للتمييز بين نقرة سريعة وتسجيل)
                         ├── رفع الإصبع < 130ms ──► يرجع [idle] + رسالة "اضغط مع الاستمرار"
                         └── مر 130ms ──────────► [holding] (يهتز + يبدأ التسجيل والعداد والموجة)
                                                     ├── سحب ناحية الإلغاء ≥ 110px ──► [canceled] (يمسح الملف المؤقت + اهتزاز) ──► [idle]
                                                     ├── سحب لأعلى ≥ 88px ───────────► [locked] (يثبّت الشريط، المستخدم يشيل إصبعه)
                                                     │                                    ├── Pause ──► [paused] ──► Resume ──► [locked]
                                                     │                                    ├── Delete ─► [canceled] ──► [idle]
                                                     │                                    └── Send ───► [finalizing] ──► رفع متفائل ──► [idle]
                                                     ├── انقطاع / مكالمة / خلفية ────► [locked] تلقائياً (أبداً لا تضيع صوت المستخدم!)
                                                     └── رفع الإصبع في holding ──────► [finalizing]
                                                                                          ├── المدة < 600ms ──► حذف صامت ──► [idle]
                                                                                          └── المدة ≥ 600ms ──► حفظ محلي + Waveform + إرسال

2. سر السحب في العربي (RTL) — الغلطة اللي بتكسر 90% من التطبيقات
 * في الواجهة الإنجليزية (LTR)، المايك في اليمين والسحب للإلغاء بيكون لليسار (dx < 0).
 * في تطبيق عربي (RTL)، لو المايك في اليسار (آخر الصف في RTL)، السحب للإلغاء بيكون لليمين (dx > 0)!
 * القاعدة الهندسية: ممنوع تكتب dx < -110 بشكل ثابت. اقرأ Directionality.of(context) واضرب الاتجاه في إشارة (isRtl ? dx : -dx)، وامنع التداخل القطري (لو المستخدم سحب لفوق بوضوح عشان يقفل، متخليش ميْل إصبعه البسيط يفعّل الإلغاء بالغلط).
3. سر «خط رسم القلب» (ECG / Waveform) الحقيقي
إزاي الصوت يتحول لشريط بيهتز مع نبرة صوتك وميستويش بالصمت وميعملش رجة مزعجة؟
 * كل 55 مللي ثانية اسأل المسجل عن شدة الصوت بوحدة dBFS (من -160 صمت تام إلى 0 أعلى صوت ممكن).
 * قص الضوضاء (Noise Gate): صوت الغرفة الهادئة بيكون حوالي -50 dBFS، والكلام العالي -5 dBFS. بنحوّل المدى ده لرقم بين 0.0 و1.0:
   
 * منحنى الإدراك البشري (Gamma Curve): ودن الإنسان بتسمع الأصوات الهادئة بوضوح أكتر من المعادلة الخطية، فنرفع القيمة لأس 0.72 عشان الهمس يبان حيّ والصريخ ما يخبطش كل الأعمدة للسقف.
 * تنعيم الهجوم والهبوط (EMA Attack / Release):
   * لما الصوت يعلى (Attack): استجابة سريعة (alpha = 0.65) عشان تحس إن الخط «بيقفز» مع الحرف فوراً.
   * لما الصوت يسكت (Release): هبوط ناعم (alpha = 0.25) عشان يرجع لخط الصمت المُنقط زي رسم القلب من غير رعشة.
 * الاحتفاظ بـ 48 نقطة فقط لـ Supabase: عند انتهاء التسجيل، بنضغط كل عينات التسجيل لـ 48 رقم صحيح من 0 إلى 100 (يعني 48 بايت بس!). يتخزنوا جوه صف الرسالة، فالمُستقبِل يشوف شكل الموجة فوراً في chat_voice_bubble.dart قبل حتى ما يحمّل ملف الصوت!
4. ليه بنستخدم Listener مش GestureDetector؟
جوه شاشة الشات بيكون فيه ListView، وأحياناً PageView أو SwipeToReply. الـ GestureDetector بيدخل خناقة اسمها Gesture Arena ممكن يتلغي فيها السحب فجأة ويسقط التسجيل! أما Listener بيستقبل إحداثيات الإصبع الخام (onPointerDown / onPointerMove / onPointerUp / onPointerCancel) مباشرةً من غير ما حد يسرقها، مع شرط ذهبي: لا تحذف زر المايك من الشجرة أثناء السحب — حرّكه بـ Transform فقط عشان تفضل أحداث اللمس شغالة لحد ما يشيل إصبعه.
ثانياً: الأيقونات اللي ممنوع إنستيك يغيّرها (الذاكرة العضلية للمستخدم)
المستخدم بيقعد على واتساب ساعات يومياً؛ أي اختراع في شكل أو اتجاه الأيقونة الأساسية بيخلّيه يحس إن التطبيق غريب ومربك. إنستيك مسموح له يغيّر الستايل (سماكة الخط، الوهج السياني #00E5FF، خلفية OLED #030306، الأنيميشن، الهزّة) — لكن ممنوع يغيّر رمز الأيقونة أو اتجاهها المنطقي:
| الأيقونة | اللي ممنوع يتغيّر | القاعدة في RTL | المسموح تخصيصه |
|---|---|---|---|
| الميكروفون (Mic) | شكل المايك المعروف | ثابت مكانه عند نهاية شريط الكتابة | هالة نبض سيانية/ياقوتية، وتكبير سلس وقت التسجيل |
| الإرسال (Send) | الطيارة الورقية / السهم الواضح | يتعكس أفقياً ليشير لليسار في العربي | تلوين سياني + دوران سلس (AnimatedSwitcher) وقت التبديل مع المايك |
| سلة المهملات (Trash) | شكل السلة الواضحة | ثابتة أثناء السحب | غطاء يفتح بزاوية مع سقوط المايك جواها + لون أحمر ياقوتي |
| القفل (Lock) | قفل معدني واضح | فوق المايك مباشرة | يتحول من مفتوح لمقفول بوهج ذهبي إمبراطوري |
| تشغيل / إيقاف مؤقت | مثلث Play / شريطين Pause | ثابت (لا يُعكس!) | دائرة تحميل رفيعة وقت التحميل من media_cache.dart |
| علامات الإرسال (✓/✓✓/ساعة) | ساعة للانتظار، صح واحدة للخادم، صحّين للاستلام والقراءة | ترتيب ثابت لا ينخفض للخلف أبداً | تلوين القراءة بسياني متوهّج #00E5FF بدل الرمادي |
| سهم الرد (Reply) | السهم المنحني | يعكس اتجاه الانحناء ليناسب اتجاه الرسالة | تعبئة دائرية تقدمية مع مقدار السحب |
| المرفقات / الكاميرا / الاتصال | مشبك ورق، كاميرا، سماعة هاتف، كاميرا فيديو | ثابت | وزن خط موحد (Stroke) مع لمسة نيون هادئة |
| قفل التشفير (Shield/Lock) | قفل أمان تقليدي | ثابت | لون هادئ مطمئن بدون مبالغة |
| رجوع / مشاركة / نسخ / حذف / تثبيت / كتم | الأيقونات القياسية للنظام | زر الرجوع يتعكس لليمين في RTL | توحيد الحجم داخل design_tokens (24dp غالباً) |
ثالثاً: خريطة الإعدادات — كل زرار في الإعدادات بيتربط بإيه بالظبط؟
مفيش فايدة لصفحة إعدادات «ديكور». كل سويتش لازم يتخزن بمفتاح صريح ويكون له مستهلك حقيقي (Runtime Hook) في الكود:
| الإعداد (في واجهة رسايل) | مفتاح التخزين المحلي | يرتبط بإيه في التطبيق؟ | الأثر الفعلي (موبايل داتا / بطارية / UX) |
|---|---|---|---|
| التشغيل التلقائي للرسالة التالية | voice.autoplay_next | ChatVoiceQueueController | لما يخلص فويس نوت يبدأ اللي بعده فوراً (لا يشتغل لو فيه مكالمة) |
| تبديل لسماعة الأذن عند التقريب | voice.earpiece_proximity | ProximityAudioRouter + chat_voice_bubble.dart | يحوّل الصوت للسماعة العلوية ويقفل الشاشة لمنع اللمس بالخد |
| جودة تسجيل الصوت (اقتصادي / عالي) | voice.bitrate_mode | VoiceRecordController | الاقتصادي 24kbps (ممتاز لباقة الموبايل — الدقيقة ≈ 180KB!) والعالي 48kbps |
| الاهتزازات التكتيكية (Haptics) | ux.haptics_enabled | AppHaptics.trigger() | بوابة واحدة لكل اهتزازات التسجيل والرد والتفاعل بدل تكرار الشرط في 60 شاشة |
| تقليل الحركة (Reduce Motion) | ux.reduce_motion | LiveWaveformPainter + PresencePulseDot | يثبّت الوهج النابض لتوفير البطارية وراحة العين (ويحترم إعداد النظام) |
| مفتاح الإدخال للإرسال (Enter-is-Send) | chat.enter_sends | ChatComposerInput | يغيّر TextInputAction من سطر جديد لإرسال |
| التحميل التلقائي على الباقة / Wi-Fi | media.autodownload_mobile / media.autodownload_wifi | media_service.dart + cached_media_image.dart | يمنع سحب الباقة؛ الصور تبان كمعاينة ضبابية لحد ما المستخدم يلمسها |
| الحد الأقصى للكاش ومسح الكاش | media.cache_max_mb | media_cache.dart (LRU) | يمسح أقدم ملفات فقط ولا يمسح قائمة الانتظار أو ملفات الرفع النشطة |
| الإشعارات الديناميكية في الخلفية | notif.dynamic_enabled | NotificationRouter | يفعّل البوب-أب مع الرد المباشر، ويكتم إشعار الشات المفتوح حالياً |
| إخفاء نص الرسالة في الإشعار | notif.hide_preview | NotificationPayloadBuilder | يعرض «رسالة صوتية جديدة» أو «رسالة جديدة» فقط لخصوصية الشاشة المقفولة |
| ظهور «متصل الآن» وآخر ظهور | privacy.presence_visible | PresenceManager + Supabase Presence | بقاعدة التماثل: لو قفلته عن الناس، يتقفل عنك رؤية حضورهم |
| مؤشرات الكتابة والتسجيل | privacy.typing_broadcast | Supabase Realtime Broadcast | يوقف إرسال حدث typing / recording_audio اللحظي |
| إيصالات القراءة (الصحّين السيان) | privacy.read_receipts | ReadReceiptController | يمنع ترقية حالة الرسالة لـ read للمرسل (باستثناء الجروبات كواتساب) |
رابعاً: الهيكلة المعمارية + مفاتيح التشغيل + ربط Supabase
شجرة الملفات النظيفة داخل lib/
lib/
├── core/
│   ├── design_tokens/
│   │   ├── app_tokens.dart          # الألوان، الخطوط (Cairo)، المسافات، السرعات
│   │   └── voice_tokens.dart        # كل ثوابت الصوت والسحب والموجة (ممنوع أرقام سائبة!)
│   ├── flags/
│   │   └── feature_flags.dart       # مفاتيح التشغيل الآمنة (Kill Switches)
│   ├── haptics/
│   │   └── app_haptics.dart         # بوابة موحدة لـ HapticFeedback
│   └── settings/
│       └── app_settings_store.dart  # المصدر الوحيد للحقيقة لكل الإعدادات أعلاه
├── features/
│   ├── media/                       # ملفاتك الحالية:
│   │   ├── media_cache.dart         # (تخزين محلي LRU + لا تفحص statSync جوه sort!)
│   │   ├── media_service.dart       # (رفع/تنزيل + إعادة محاولة)
│   │   └── cached_media_image.dart  # (عرض فوري من الكاش بدون وميض)
│   ├── chat/
│   │   ├── voice/
│   │   │   ├── audio_recorder_adapter.dart  # واجهة مجردة تفصل التطبيق عن أي مكتبة صوت
│   │   │   ├── waveform_engine.dart         # تحويل dBFS -> منحنى ECG + ضغط 48 نقطة
│   │   │   ├── voice_record_controller.dart # ماكينة الحالات + RTL + Stopwatch + أمان الانقطاع
│   │   │   ├── voice_composer_widgets.dart  # LiveWaveformPainter + Listener Button + Scrubber
│   │   │   └── chat_voice_bubble.dart       # فقاعة التشغيل (تستقبل الـ 48 نقطة جاهزة)
│   │   └── widgets/
│   │       ├── swipe_to_reply_wrapper.dart  # السحب للرد
│   │       ├── status_ring_and_ticks.dart   # حلقة الحالة + الصحّين + نقطة متصل الآن
│   │       └── message_context_overlay.dart # قائمة الضغط المطول والتفاعلات
└── features/presence/
    └── presence_manager.dart        # نبضة خفيفة مرتبطة بـ AppLifecycleState

مفاتيح التشغيل (Feature Flags) — عشان تشغّل أو تفصل أي ميزة في ثانية
بدل ما الكود يتشابك، اعمل كلاس بسيط بيتقري منه كل Widget عشان لو حصل خلل في إصدار تقدر تقفله بدون كسر الـ 1085+ اختبار:
abstract final class FeatureFlags {
  static const bool voiceLockAndPause = true;
  static const bool liveEcgWaveform = true;
  static const bool waveformScrubbing = true;
  static const bool swipeToReply = true;
  static const bool dynamicInAppNotifications = true;
  static const bool typingBroadcast = true;
  static const bool storySegmentedRing = true;
}

شكل الرسالة في Supabase (السر في السرعة وقلّة استهلاك الباقة)
 * حفظ الرسالة الصوتية في جدول messages:
-- عمود إضافي/JSONB جوه جدول الرسائل (مثال للتوضيح)
{
  "local_id": "uuid-v4-from-client",   -- مفتاح منع التكرار (Idempotency)
  "type": "voice",
  "media_path": "voices/chat_12/msg_98.m4a",
  "duration_ms": 14320,
  "file_size_bytes": 44120,
  "waveform": [8, 12, 34, 67, 81, 45, 19, 9, ...], -- 48 رقم صحيح من 0..100 (≈ 48 بايت!)
  "status": "sent" -- pending (محلي فقط) -> sent -> delivered -> read
}

 * قاعدة ذهبية لـ Realtime:
   * مؤشرات «يكتب الآن…» و«يسجل رسالة صوتية…» تروح على Supabase Realtime Broadcast (رسالة عابرة في الذاكرة — ممنوع تتكتب في جدول Postgres!).
   * نقطة «متصل الآن» تروح على Supabase Presence مربوطة بـ AppLifecycleState (تتشال أول ما التطبيق يروح للخلفية + Heartbeat كل 30–45 ثانية فقط لتوفير البطارية).
خامساً: الأكواد الكاملة الجاهزة للتطبيق (بدون اختصارات أو TODO)
1. lib/core/design_tokens/voice_tokens.dart
(كل رقم بصري أو زمني أو رياضي مجمّع هنا — ممنوع أي رقم سائب برّه الملف ده!)
import 'package:flutter/material.dart';

abstract final class VoiceTokens {
  // الهوية البصرية (OLED Pitch Black + Royal Accents)
  static const Color bgOled = Color(0xFF030306);
  static const Color surfaceElevated = Color(0xFF0B1018);
  static const Color surfaceBorder = Color(0xFF1A2535);
  static const Color accentCyan = Color(0xFF00E5FF);
  static const Color accentGold = Color(0xFFFFC857);
  static const Color dangerRuby = Color(0xFFFF3355);
  static const Color mutedWave = Color(0xFF2D3A4D);
  static const Color textPrimary = Color(0xFFF2F6FA);
  static const Color textSecondary = Color(0xFF8C97A8);
  static const Color tickMuted = Color(0xFF7C8798);
  static const Color tickRead = accentCyan;
  static const Color ringSeen = Color(0xFF2A313D);

  // أبعاد ومسافات السحب والواجهة
  static const double micButtonSize = 50.0;
  static const double micActiveScale = 1.55;
  static const double cancelThresholdPx = 110.0;
  static const double lockThresholdPx = 88.0;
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

  // ثوابت الموجة الصوتية (ECG / Bars)
  static const int maxLiveBars = 46;
  static const int persistedBars = 48;
  static const double minBarHeightPx = 3.0;
  static const double maxBarHeightPx = 30.0;
  static const double barWidthPx = 2.6;
  static const double barGapPx = 2.2;
  static const double barCornerRadius = 2.0;
  static const double dbFloor = -50.0;
  static const double dbCeiling = -5.0;
  static const double amplitudeGamma = 0.72;
  static const double attackAlpha = 0.65;
  static const double releaseAlpha = 0.25;
  static const double peakBlendWeight = 0.70;
  static const double meanBlendWeight = 0.30;
  static const double cancelTintStart = 0.60;
  static const double hapticMidProgress = 0.50;

  // التوقيتات وجودة التسجيل (مناسبة لباقة الموبايل)
  static const int armingDelayMs = 130;
  static const int minValidDurationMs = 600;
  static const int sampleIntervalMs = 55;
  static const int blinkCycleMs = 900;
  static const int springReturnMs = 240;
  static const int pulseCycleMs = 1600;
  static const int voiceSampleRateHz = 16000;
  static const int voiceBitrateLowBps = 24000;
  static const int voiceBitrateHighBps = 48000;
}

2. lib/features/chat/voice/waveform_engine.dart
(محرّك تحويل dBFS إلى موجة ناعمة + ضغطها إلى 48 رقم صحيح لـ Supabase بدون أي Random())
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../../../core/design_tokens/voice_tokens.dart';

class WaveformEngine {
  WaveformEngine({
    this.maxLiveBars = VoiceTokens.maxLiveBars,
    this.persistedBars = VoiceTokens.persistedBars,
  });

  final int maxLiveBars;
  final int persistedBars;

  final List<double> _history = <double>[];
  final ValueNotifier<List<double>> liveSamples = ValueNotifier<List<double>>(
    List<double>.filled(VoiceTokens.maxLiveBars, 0.0, growable: false),
  );

  double _smoothed = 0.0;
  bool _disposed = false;

  void reset() {
    _history.clear();
    _smoothed = 0.0;
    if (!_disposed) {
      liveSamples.value = List<double>.filled(maxLiveBars, 0.0, growable: false);
    }
  }

  /// تحويل قراءة الميكروفون الحقيقية (dBFS) إلى نقطة بصرية ناعمة 0..1
  void pushDbFs(double rawDbFs) {
    if (_disposed) return;

    final safeDb = (rawDbFs.isNaN || rawDbFs.isInfinite)
        ? VoiceTokens.dbFloor
        : rawDbFs.clamp(VoiceTokens.dbFloor, VoiceTokens.dbCeiling);

    final linear = (safeDb - VoiceTokens.dbFloor) /
        (VoiceTokens.dbCeiling - VoiceTokens.dbFloor);
    final shaped = math.pow(linear, VoiceTokens.amplitudeGamma).toDouble();

    final alpha = shaped > _smoothed
        ? VoiceTokens.attackAlpha
        : VoiceTokens.releaseAlpha;
    _smoothed = (_smoothed + (shaped - _smoothed) * alpha).clamp(0.0, 1.0);

    _history.add(_smoothed);

    final nextWindow = List<double>.filled(maxLiveBars, 0.0, growable: false);
    final start = math.max(0, _history.length - maxLiveBars);
    final copyLen = _history.length - start;
    final offset = maxLiveBars - copyLen;
    for (var i = 0; i < copyLen; i++) {
      nextWindow[offset + i] = _history[start + i];
    }
    liveSamples.value = nextWindow;
  }

  /// تصدير 48 رقم صحيح (0..100) لحفظهم مع الرسالة في Supabase
  List<int> exportQuantized() {
    final resampled = resample(_history, persistedBars);
    return resampled
        .map((v) => (v * 100.0).round().clamp(0, 100))
        .toList(growable: false);
  }

  /// فك التشفير عند عرض الفقاعة للمستقبِل
  static List<double> decodeQuantized(List<int> quantized) {
    if (quantized.isEmpty) {
      return List<double>.filled(VoiceTokens.persistedBars, 0.0);
    }
    return quantized
        .map((v) => (v.clamp(0, 100)) / 100.0)
        .toList(growable: false);
  }

  /// دمج ذكي: 70% ذروة الصوت (Peak) + 30% متوسط لإبقاء مخارج الحروف واضحة
  static List<double> resample(List<double> source, int targetCount) {
    if (targetCount <= 0) return const <double>[];
    if (source.isEmpty) {
      return List<double>.filled(targetCount, 0.0, growable: false);
    }
    if (source.length == 1) {
      return List<double>.filled(targetCount, source.first.clamp(0.0, 1.0),
          growable: false);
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
    _disposed = true;
    liveSamples.dispose();
  }
}

3. lib/features/chat/voice/audio_recorder_adapter.dart + voice_record_controller.dart
(المخ الهندسي: فصل تام عن أي مكتبة خارجية + عدّاد Stopwatch مقاوم لتغيير ساعة الهاتف + أمان الانقطاع + RTL)
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../../core/design_tokens/voice_tokens.dart';
import 'waveform_engine.dart';

enum VoiceRecordState {
  idle,
  arming,
  holding,
  locked,
  paused,
  finalizing,
  canceled,
}

enum _DragAxis { none, cancel, lock }

class RecordedVoicePayload {
  const RecordedVoicePayload({
    required this.localId,
    required this.localPath,
    required this.durationMs,
    required this.byteSize,
    required this.waveformQuantized,
  });

  final String localId;
  final String localPath;
  final int durationMs;
  final int byteSize;
  final List<int> waveformQuantized;
}

/// اربط الواجهة دي بأي مكتبة تسجيل موجودة فعلياً في pubspec.yaml أو MethodChannel
abstract interface class AudioRecorderAdapter {
  Future<bool> hasPermission();
  Future<bool> requestPermission();
  Future<void> start({
    required String filePath,
    required int sampleRateHz,
    required int bitRateBps,
  });
  Future<void> pause();
  Future<void> resume();
  Future<String?> stop();
  Future<void> cancel();
  Future<double> readDbFs();
}

class VoiceRecordController extends ChangeNotifier {
  VoiceRecordController({
    required AudioRecorderAdapter recorder,
    required Future<String> Function(String localId) buildFilePath,
    required String Function() generateLocalId,
    required bool Function() isHapticsEnabled,
    required bool Function() isHighQuality,
    required void Function(RecordedVoicePayload payload) onReadyToSend,
    required VoidCallback onQuickTapHint,
    required VoidCallback onPermissionDenied,
    required void Function(Object error) onRecorderError,
  })  : _recorder = recorder,
        _buildFilePath = buildFilePath,
        _generateLocalId = generateLocalId,
        _isHapticsEnabled = isHapticsEnabled,
        _isHighQuality = isHighQuality,
        _onReadyToSend = onReadyToSend,
        _onQuickTapHint = onQuickTapHint,
        _onPermissionDenied = onPermissionDenied,
        _onRecorderError = onRecorderError;

  final AudioRecorderAdapter _recorder;
  final Future<String> Function(String localId) _buildFilePath;
  final String Function() _generateLocalId;
  final bool Function() _isHapticsEnabled;
  final bool Function() _isHighQuality;
  final void Function(RecordedVoicePayload payload) _onReadyToSend;
  final VoidCallback _onQuickTapHint;
  final VoidCallback _onPermissionDenied;
  final void Function(Object error) _onRecorderError;

  final WaveformEngine waveform = WaveformEngine();
  final Stopwatch _elapsedWatch = Stopwatch();

  final ValueNotifier<Duration> elapsed = ValueNotifier<Duration>(Duration.zero);
  final ValueNotifier<double> cancelProgress = ValueNotifier<double>(0.0);
  final ValueNotifier<double> lockProgress = ValueNotifier<double>(0.0);

  VoiceRecordState _state = VoiceRecordState.idle;
  VoiceRecordState get state => _state;

  Offset? _origin;
  _DragAxis _axis = _DragAxis.none;
  Timer? _armTimer;
  Timer? _sampleTimer;
  String? _activeLocalId;
  String? _activePath;
  bool _midCancelHapticFired = false;
  bool _midLockHapticFired = false;
  bool _samplingInFlight = false;
  bool _disposed = false;

  void _hapticLight() {
    if (_isHapticsEnabled()) HapticFeedback.lightImpact();
  }

  void _hapticMedium() {
    if (_isHapticsEnabled()) HapticFeedback.mediumImpact();
  }

  void _hapticHeavy() {
    if (_isHapticsEnabled()) HapticFeedback.heavyImpact();
  }

  void _hapticTick() {
    if (_isHapticsEnabled()) HapticFeedback.selectionClick();
  }

  void _setState(VoiceRecordState next) {
    if (_disposed || _state == next) return;
    _state = next;
    notifyListeners();
  }

  void onPointerDown(Offset globalPosition) {
    if (_disposed || _state != VoiceRecordState.idle) return;
    _origin = globalPosition;
    _axis = _DragAxis.none;
    _midCancelHapticFired = false;
    _midLockHapticFired = false;
    cancelProgress.value = 0.0;
    lockProgress.value = 0.0;
    _setState(VoiceRecordState.arming);

    _armTimer?.cancel();
    _armTimer = Timer(
      const Duration(milliseconds: VoiceTokens.armingDelayMs),
      () => unawaited(_beginRecording()),
    );
  }

  Future<void> _beginRecording() async {
    if (_disposed || _state != VoiceRecordState.arming) return;

    try {
      var granted = await _recorder.hasPermission();
      if (!granted) {
        granted = await _recorder.requestPermission();
      }
      if (!granted) {
        _resetToIdle();
        _onPermissionDenied();
        return;
      }
      // تحقق إن المستخدم مشال إصبعه وقت ما إذن المايك كان مفتوح
      if (_disposed || _state != VoiceRecordState.arming) return;

      final localId = _generateLocalId();
      final path = await _buildFilePath(localId);
      _activeLocalId = localId;
      _activePath = path;

      waveform.reset();
      _elapsedWatch
        ..reset()
        ..start();
      elapsed.value = Duration.zero;

      await _recorder.start(
        filePath: path,
        sampleRateHz: VoiceTokens.voiceSampleRateHz,
        bitRateBps: _isHighQuality()
            ? VoiceTokens.voiceBitrateHighBps
            : VoiceTokens.voiceBitrateLowBps,
      );

      if (_disposed || _state != VoiceRecordState.arming) {
        await _recorder.cancel();
        return;
      }

      _hapticMedium();
      _setState(VoiceRecordState.holding);
      _startSamplingLoop();
    } catch (e) {
      await _safeCancelRecorder();
      _resetToIdle();
      _onRecorderError(e);
    }
  }

  void _startSamplingLoop() {
    _sampleTimer?.cancel();
    _sampleTimer = Timer.periodic(
      const Duration(milliseconds: VoiceTokens.sampleIntervalMs),
      (_) => unawaited(_tickSample()),
    );
  }

  Future<void> _tickSample() async {
    if (_disposed ||
        (_state != VoiceRecordState.holding &&
            _state != VoiceRecordState.locked)) {
      return;
    }
    elapsed.value = _elapsedWatch.elapsed;
    if (_samplingInFlight) return;
    _samplingInFlight = true;
    try {
      final db = await _recorder.readDbFs();
      if (!_disposed &&
          (_state == VoiceRecordState.holding ||
              _state == VoiceRecordState.locked)) {
        waveform.pushDbFs(db);
      }
    } catch (_) {
      // تجاهل القراءة الفردية المتعثرة للحفاظ على استمرار التسجيل
    } finally {
      _samplingInFlight = false;
    }
  }

  /// تتبع الإصبع مع احترام RTL:
  /// في العربي (RTL) المايك يسار الشاشة => السحب لليمين (+dx) يلغي
  /// في الإنجليزي (LTR) المايك يمين الشاشة => السحب لليسار (-dx) يلغي
  void onPointerMove(Offset globalPosition, {required bool isRtl}) {
    if (_disposed || _origin == null || _state != VoiceRecordState.holding) {
      return;
    }

    final delta = globalPosition - _origin!;
    final cancelAxis = isRtl ? delta.dx : -delta.dx;
    final lockAxis = -delta.dy;

    if (_axis == _DragAxis.none) {
      if (cancelAxis > VoiceTokens.axisCommitPx && cancelAxis >= lockAxis) {
        _axis = _DragAxis.cancel;
      } else if (lockAxis > VoiceTokens.axisCommitPx) {
        _axis = _DragAxis.lock;
      }
    }

    if (_axis == _DragAxis.cancel) {
      final p = (cancelAxis / VoiceTokens.cancelThresholdPx).clamp(0.0, 1.0);
      cancelProgress.value = p;
      lockProgress.value = 0.0;
      if (p >= VoiceTokens.hapticMidProgress && !_midCancelHapticFired) {
        _midCancelHapticFired = true;
        _hapticTick();
      }
      if (p >= 1.0) {
        unawaited(cancelRecording());
      }
    } else if (_axis == _DragAxis.lock) {
      final p = (lockAxis / VoiceTokens.lockThresholdPx).clamp(0.0, 1.0);
      lockProgress.value = p;
      cancelProgress.value = 0.0;
      if (p >= VoiceTokens.hapticMidProgress && !_midLockHapticFired) {
        _midLockHapticFired = true;
        _hapticTick();
      }
      if (p >= 1.0) {
        _lockRecording();
      }
    }
  }

  void onPointerUp() {
    if (_disposed) return;
    _armTimer?.cancel();

    if (_state == VoiceRecordState.arming) {
      _resetToIdle();
      _onQuickTapHint();
      return;
    }
    if (_state == VoiceRecordState.holding) {
      unawaited(sendRecording());
    }
  }

  void onPointerCancel() {
    if (_disposed) return;
    _armTimer?.cancel();
    if (_state == VoiceRecordState.arming) {
      _resetToIdle();
    } else if (_state == VoiceRecordState.holding) {
      // عند انقطاع اللمس بسبب مكالمة أو إيماءة نظام: اثبّت التسجيل ولا تضيعه!
      _lockRecording();
    }
  }

  /// استدعيها من WidgetsBindingObserver عند AppLifecycleState.paused
  void onAppPaused() {
    if (_state == VoiceRecordState.holding) {
      _lockRecording();
    }
  }

  void _lockRecording() {
    if (_disposed || _state != VoiceRecordState.holding) return;
    cancelProgress.value = 0.0;
    lockProgress.value = 1.0;
    _hapticHeavy();
    _setState(VoiceRecordState.locked);
  }

  Future<void> togglePauseResume() async {
    if (_disposed) return;
    try {
      if (_state == VoiceRecordState.locked) {
        await _recorder.pause();
        _elapsedWatch.stop();
        _sampleTimer?.cancel();
        _hapticLight();
        _setState(VoiceRecordState.paused);
      } else if (_state == VoiceRecordState.paused) {
        await _recorder.resume();
        _elapsedWatch.start();
        _startSamplingLoop();
        _hapticLight();
        _setState(VoiceRecordState.locked);
      }
    } catch (e) {
      _onRecorderError(e);
    }
  }

  Future<void> cancelRecording() async {
    if (_disposed ||
        _state == VoiceRecordState.idle ||
        _state == VoiceRecordState.canceled) {
      return;
    }
    _armTimer?.cancel();
    _sampleTimer?.cancel();
    _elapsedWatch.stop();
    _setState(VoiceRecordState.canceled);
    _hapticLight();

    await _safeCancelRecorder();
    await _deleteTempFile(_activePath);
    _resetToIdle();
  }

  Future<void> sendRecording() async {
    if (_disposed ||
        (_state != VoiceRecordState.holding &&
            _state != VoiceRecordState.locked &&
            _state != VoiceRecordState.paused)) {
      return;
    }

    _sampleTimer?.cancel();
    _elapsedWatch.stop();
    final durationMs = _elapsedWatch.elapsedMilliseconds;
    final localId = _activeLocalId;
    final fallbackPath = _activePath;

    _setState(VoiceRecordState.finalizing);

    if (durationMs < VoiceTokens.minValidDurationMs || localId == null) {
      await _safeCancelRecorder();
      await _deleteTempFile(fallbackPath);
      _resetToIdle();
      _onQuickTapHint();
      return;
    }

    try {
      final finalPath = await _recorder.stop() ?? fallbackPath;
      if (finalPath == null) {
        _resetToIdle();
        return;
      }
      final file = File(finalPath);
      final size = await file.exists() ? await file.length() : 0;
      if (size == 0) {
        _resetToIdle();
        return;
      }

      final payload = RecordedVoicePayload(
        localId: localId,
        localPath: finalPath,
        durationMs: durationMs,
        byteSize: size,
        waveformQuantized: waveform.exportQuantized(),
      );
      _hapticMedium();
      _resetToIdle();
      _onReadyToSend(payload);
    } catch (e) {
      await _safeCancelRecorder();
      await _deleteTempFile(fallbackPath);
      _resetToIdle();
      _onRecorderError(e);
    }
  }

  Future<void> _safeCancelRecorder() async {
    try {
      await _recorder.cancel();
    } catch (_) {}
  }

  Future<void> _deleteTempFile(String? path) async {
    if (path == null) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  void _resetToIdle() {
    _armTimer?.cancel();
    _sampleTimer?.cancel();
    _elapsedWatch
      ..stop()
      ..reset();
    _origin = null;
    _axis = _DragAxis.none;
    _activeLocalId = null;
    _activePath = null;
    if (!_disposed) {
      elapsed.value = Duration.zero;
      cancelProgress.value = 0.0;
      lockProgress.value = 0.0;
      waveform.reset();
      _setState(VoiceRecordState.idle);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _armTimer?.cancel();
    _sampleTimer?.cancel();
    unawaited(_safeCancelRecorder());
    elapsed.dispose();
    cancelProgress.dispose();
    lockProgress.dispose();
    waveform.dispose();
    super.dispose();
  }
}

4. lib/features/chat/voice/voice_composer_widgets.dart
(الموجة السريعة بـ 60FPS عبر CustomPainter معزول + زر المايك بـ Listener + فقاعة التشغيل القابلة للتقديم/الترجيع)
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/design_tokens/voice_tokens.dart';
import 'voice_record_controller.dart';

/// رسام الموجة الصوتية الحية: يرسم خط رسم القلب المُنقط + الأعمدة النابضة بدون rebuild للشاشة
class LiveWaveformPainter extends CustomPainter {
  LiveWaveformPainter({
    required this.samples,
    required this.barColor,
    required this.baselineColor,
    required this.isRtl,
  }) : super(repaint: samples);

  final ValueListenable<List<double>> samples;
  final Color barColor;
  final Color baselineColor;
  final bool isRtl;

  @override
  void paint(Canvas canvas, Size size) {
    final values = samples.value;
    if (values.isEmpty) return;

    final centerY = size.height / 2;
    final step = VoiceTokens.barWidthPx + VoiceTokens.barGapPx;
    final visibleCount = math.min(
      values.length,
      math.max(1, (size.width / step).floor()),
    );

    final activePaint = Paint()
      ..color = barColor
      ..style = PaintingStyle.fill;
    final dotPaint = Paint()
      ..color = baselineColor
      ..style = PaintingStyle.fill;

    for (var i = 0; i < visibleCount; i++) {
      final sampleIndex = values.length - visibleCount + i;
      final amp = values[sampleIndex].clamp(0.0, 1.0);
      final height = VoiceTokens.minBarHeightPx +
          amp * (VoiceTokens.maxBarHeightPx - VoiceTokens.minBarHeightPx);

      final slot = visibleCount - 1 - i;
      final x = isRtl
          ? slot * step
          : size.width - (slot * step) - VoiceTokens.barWidthPx;

      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x + VoiceTokens.barWidthPx / 2, centerY),
          width: VoiceTokens.barWidthPx,
          height: height,
        ),
        const Radius.circular(VoiceTokens.barCornerRadius),
      );

      // لو الصوت شبه صامت يرسم نقطة خط رسم قلب هادئة
      canvas.drawRRect(rect, amp > 0.04 ? activePaint : dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant LiveWaveformPainter oldDelegate) =>
      oldDelegate.barColor != barColor ||
      oldDelegate.baselineColor != baselineColor ||
      oldDelegate.isRtl != isRtl;
}

/// زر التسجيل المقاوم لخناقة الـ ScrollView (يبقى ثابتاً بالشجرة طوال السحب!)
class VoiceRecordButton extends StatelessWidget {
  const VoiceRecordButton({
    super.key,
    required this.controller,
  });

  final VoiceRecordController controller;

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return ListenableBuilder(
      listenable: Listenable.merge([
        controller,
        controller.cancelProgress,
        controller.lockProgress,
      ]),
      builder: (context, _) {
        final holding = controller.state == VoiceRecordState.holding;
        final cancelP = controller.cancelProgress.value;
        final lockP = controller.lockProgress.value;
        final dirSign = isRtl ? 1.0 : -1.0;

        final tx = dirSign * cancelP * (VoiceTokens.cancelThresholdPx * 0.65);
        final ty = -lockP * (VoiceTokens.lockThresholdPx * 0.45);
        final bgColor = Color.lerp(
          VoiceTokens.accentCyan,
          VoiceTokens.dangerRuby,
          ((cancelP - VoiceTokens.cancelTintStart) /
                  (1.0 - VoiceTokens.cancelTintStart))
              .clamp(0.0, 1.0),
        )!;

        return Semantics(
          button: true,
          label: 'اضغط مع الاستمرار لتسجيل رسالة صوتية',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => controller.onPointerDown(e.position),
            onPointerMove: (e) =>
                controller.onPointerMove(e.position, isRtl: isRtl),
            onPointerUp: (_) => controller.onPointerUp(),
            onPointerCancel: (_) => controller.onPointerCancel(),
            child: Transform.translate(
              offset: Offset(tx, ty),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 120),
                scale: holding ? VoiceTokens.micActiveScale : 1.0,
                child: Container(
                  width: VoiceTokens.micButtonSize,
                  height: VoiceTokens.micButtonSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: bgColor,
                    boxShadow: holding
                        ? [
                            BoxShadow(
                              color: bgColor.withValues(alpha: 0.45),
                              blurRadius: 18,
                              spreadRadius: 3,
                            ),
                          ]
                        : null,
                  ),
                  child: Icon(
                    cancelP > VoiceTokens.cancelTintStart
                        ? Icons.delete_outline_rounded
                        : Icons.mic_rounded,
                    size: VoiceTokens.iconSizeLg,
                    color: VoiceTokens.bgOled,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// شريط الموجة الجاهز داخل فقاعة التشغيل chat_voice_bubble.dart مع دعم اللمس والتقديم (Scrubbing)
class PlaybackWaveformScrubber extends StatelessWidget {
  const PlaybackWaveformScrubber({
    super.key,
    required this.normalizedBars,
    required this.progress,
    required this.onSeek,
  });

  final List<double> normalizedBars;
  final double progress; // 0..1
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    void handleSeek(Offset local, double width) {
      if (width <= 0) return;
      final raw = (local.dx / width).clamp(0.0, 1.0);
      onSeek(isRtl ? (1.0 - raw) : raw);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => handleSeek(d.localPosition, width),
          onHorizontalDragUpdate: (d) => handleSeek(d.localPosition, width),
          child: SizedBox(
            height: VoiceTokens.maxBarHeightPx + VoiceTokens.touchPaddingPx,
            width: double.infinity,
            child: CustomPaint(
              painter: _StaticPlaybackPainter(
                bars: normalizedBars,
                progress: progress.clamp(0.0, 1.0),
                isRtl: isRtl,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StaticPlaybackPainter extends CustomPainter {
  _StaticPlaybackPainter({
    required this.bars,
    required this.progress,
    required this.isRtl,
  });

  final List<double> bars;
  final double progress;
  final bool isRtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    final slotWidth = size.width / bars.length;
    final barW = math.min(VoiceTokens.barWidthPx, slotWidth * 0.62);
    final centerY = size.height / 2;

    final playedPaint = Paint()..color = VoiceTokens.accentCyan;
    final unplayedPaint = Paint()..color = VoiceTokens.mutedWave;

    for (var i = 0; i < bars.length; i++) {
      final amp = bars[i].clamp(0.0, 1.0);
      final h = VoiceTokens.minBarHeightPx +
          amp * (VoiceTokens.maxBarHeightPx - VoiceTokens.minBarHeightPx);

      final visualIdx = isRtl ? (bars.length - 1 - i) : i;
      final cx = (visualIdx + 0.5) * slotWidth;
      final played = (i / bars.length) <= progress;

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, centerY), width: barW, height: h),
          const Radius.circular(VoiceTokens.barCornerRadius),
        ),
        played ? playedPaint : unplayedPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StaticPlaybackPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.isRtl != isRtl ||
      !listEquals(oldDelegate.bars, bars);
}

5. lib/features/chat/widgets/swipe_to_reply_wrapper.dart
(السحب للرد بمقاومة فيزيائية «مطاطية» واهتزاز مرة واحدة عند تخطي العتبة)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/design_tokens/voice_tokens.dart';

class SwipeToReplyWrapper extends StatefulWidget {
  const SwipeToReplyWrapper({
    super.key,
    required this.child,
    required this.onReply,
    required this.hapticsEnabled,
    this.dragFromStartToEnd = true,
  });

  final Widget child;
  final VoidCallback onReply;
  final bool hapticsEnabled;
  final bool dragFromStartToEnd;

  @override
  State<SwipeToReplyWrapper> createState() => _SwipeToReplyWrapperState();
}

class _SwipeToReplyWrapperState extends State<SwipeToReplyWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _returnCtrl;
  double _dragPx = 0.0;
  bool _thresholdTriggered = false;

  @override
  void initState() {
    super.initState();
    _returnCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: VoiceTokens.springReturnMs),
    )..addListener(() {
        setState(() {
          _dragPx *= (1.0 - Curves.easeOutCubic.transform(_returnCtrl.value));
        });
      });
  }

  void _onDragUpdate(DragUpdateDetails d, bool isRtl) {
    final sign = widget.dragFromStartToEnd
        ? (isRtl ? -1.0 : 1.0)
        : (isRtl ? 1.0 : -1.0);
    final raw = (_dragPx + d.delta.dx * sign).clamp(0.0, VoiceTokens.replyMaxDragPx);

    // مقاومة مطاطية ناعمة بعد العتبة
    final damped = raw <= VoiceTokens.replyThresholdPx
        ? raw
        : VoiceTokens.replyThresholdPx +
            (raw - VoiceTokens.replyThresholdPx) * VoiceTokens.replyTailFactor;

    if (damped >= VoiceTokens.replyThresholdPx && !_thresholdTriggered) {
      _thresholdTriggered = true;
      if (widget.hapticsEnabled) HapticFeedback.lightImpact();
    } else if (damped < VoiceTokens.replyThresholdPx) {
      _thresholdTriggered = false;
    }

    setState(() => _dragPx = damped);
  }

  void _onDragEnd(DragEndDetails _) {
    if (_thresholdTriggered) {
      widget.onReply();
    }
    _thresholdTriggered = false;
    _returnCtrl.forward(from: 0.0);
  }

  @override
  void dispose() {
    _returnCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final sign = widget.dragFromStartToEnd
        ? (isRtl ? -1.0 : 1.0)
        : (isRtl ? 1.0 : -1.0);
    final progress = (_dragPx / VoiceTokens.replyThresholdPx).clamp(0.0, 1.0);

    return GestureDetector(
      onHorizontalDragUpdate: (d) => _onDragUpdate(d, isRtl),
      onHorizontalDragEnd: _onDragEnd,
      onHorizontalDragCancel: () => _returnCtrl.forward(from: 0.0),
      child: Stack(
        alignment: widget.dragFromStartToEnd
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.centerEnd,
        children: [
          if (_dragPx > 2.0)
            Opacity(
              opacity: progress,
              child: Transform.scale(
                scale: 0.55 + (progress * 0.45),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: VoiceTokens.surfaceElevated,
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(6.0),
                      child: Icon(
                        Icons.reply_rounded,
                        size: VoiceTokens.iconSizeMd,
                        color: VoiceTokens.accentCyan,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_dragPx * sign, 0.0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

6. lib/features/chat/widgets/status_ring_and_ticks.dart
(حلقة الحالة المقسّمة زي واتساب/إنستغرام + علامات الصحّين + نقطة «متصل الآن» الموفرة للبطارية)
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/design_tokens/voice_tokens.dart';

enum MessageDeliveryStatus { pending, sent, delivered, read, failed }

class StatusRingPainter extends CustomPainter {
  const StatusRingPainter({
    required this.totalSegments,
    required this.unseenSegments,
  });

  final int totalSegments;
  final int unseenSegments;

  @override
  void paint(Canvas canvas, Size size) {
    if (totalSegments <= 0) return;

    final rect = Offset.zero & size;
    final insetRect = rect.deflate(VoiceTokens.ringStrokeWidth / 2);
    final gap = totalSegments == 1 ? 0.0 : VoiceTokens.ringGapRadians;
    final sweep = (2 * math.pi / totalSegments) - gap;

    final unseenPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = VoiceTokens.ringStrokeWidth
      ..color = VoiceTokens.accentCyan;

    final seenPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = VoiceTokens.ringStrokeWidth
      ..color = VoiceTokens.ringSeen;

    final startBase = -math.pi / 2;
    for (var i = 0; i < totalSegments; i++) {
      final start = startBase + i * (sweep + gap) + (gap / 2);
      final isUnseen = i < unseenSegments;
      canvas.drawArc(
        insetRect,
        start,
        math.max(0.02, sweep),
        false,
        isUnseen ? unseenPaint : seenPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant StatusRingPainter oldDelegate) =>
      oldDelegate.totalSegments != totalSegments ||
      oldDelegate.unseenSegments != unseenSegments;
}

class MessageTicks extends StatelessWidget {
  const MessageTicks({
    super.key,
    required this.status,
  });

  final MessageDeliveryStatus status;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      MessageDeliveryStatus.pending => const Icon(
          Icons.schedule_rounded,
          size: VoiceTokens.iconSizeSm,
          color: VoiceTokens.tickMuted,
        ),
      MessageDeliveryStatus.sent => const Icon(
          Icons.check_rounded,
          size: VoiceTokens.iconSizeSm,
          color: VoiceTokens.tickMuted,
        ),
      MessageDeliveryStatus.delivered => const Icon(
          Icons.done_all_rounded,
          size: VoiceTokens.iconSizeSm,
          color: VoiceTokens.tickMuted,
        ),
      MessageDeliveryStatus.read => const Icon(
          Icons.done_all_rounded,
          size: VoiceTokens.iconSizeSm,
          color: VoiceTokens.tickRead,
        ),
      MessageDeliveryStatus.failed => const Icon(
          Icons.error_outline_rounded,
          size: VoiceTokens.iconSizeSm,
          color: VoiceTokens.dangerRuby,
        ),
    };
  }
}

/// نقطة «متصل الآن» الموفرة للبطارية: تقف تماماً عند reduceMotion أو الخلفية
class PresencePulseDot extends StatefulWidget {
  const PresencePulseDot({
    super.key,
    required this.isOnline,
    required this.reduceMotion,
  });

  final bool isOnline;
  final bool reduceMotion;

  @override
  State<PresencePulseDot> createState() => _PresencePulseDotState();
}

class _PresencePulseDotState extends State<PresencePulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: VoiceTokens.pulseCycleMs),
    );
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant PresencePulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (widget.isOnline && !widget.reduceMotion) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0.0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOnline) return const SizedBox.shrink();

    return AnimatedBuilder(
      animation: _pulse,
      builder: (_, __) {
        final glow = 2.0 + (_pulse.value * 5.0);
        return Container(
          width: VoiceTokens.presenceDotSize,
          height: VoiceTokens.presenceDotSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: VoiceTokens.accentCyan,
            border: Border.all(
              color: VoiceTokens.bgOled,
              width: VoiceTokens.presenceDotBorder,
            ),
            boxShadow: widget.reduceMotion
                ? null
                : [
                    BoxShadow(
                      color: VoiceTokens.accentCyan.withValues(alpha: 0.6),
                      blurRadius: glow,
                    ),
                  ],
          ),
        );
      },
    );
  }
}

طريقة التفعيل والصلاحيات
 * في android/app/src/main/AndroidManifest.xml:
   <uses-permission android:name="android.permission.RECORD_AUDIO" />
<uses-permission android:name="android.permission.VIBRATE" />
<uses-permission android:name="android.permission.WAKE_LOCK" />
<uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />

 * في ios/Runner/Info.plist: أضف NSMicrophoneUsageDescription برسالة عربية واضحة تشرح سبب الإذن (عشان أبل وجوجل ما يرفضوش التطبيق).
 * اربط AudioRecorderAdapter بالمكتبة الموجودة فعلياً في مشروعك (بدون إضافة مكتبة تانية مكررة) وفعّل WidgetsBindingObserver في شاشة الشات لاستدعاء voiceController.onAppPaused() لما التطبيق ينزل للخلفية.
 * أثناء الإرسال (Optimistic UI): أول ما onReadyToSend تشتغل، ارسم الفقاعة فوراً بمسار الملف المحلي + الـ waveformQuantized + حالة pending (الساعة) وابدأ الرفع في الخلفية عبر media_service.dart؛ ولو النت قطع تتحوّل لأيقونة إعادة المحاولة (failed) ومتضيعش أبداً!
سادساً: باقي الأنظمة المشابهة في تطبيق زي واتساب (خريطة سريعة عشان تطبّق نفس الجودة)
 * شريط الكتابة المتحوّل (Mic ↔ Send): استخدم AnimatedSwitcher مع ScaleTransition لما النص يتحوّل من فاضي لمليان (text.trim().isNotEmpty) مع Debouncer مدته 400ms قبل إرسال typing عبر Supabase Broadcast عشان ما تحرقش الشبكة مع كل حرف.
 * قائمة الضغط المطول والتفاعلات (Context Menu + Reactions): ضع الخلفية جوه BackdropFilter بـ Blur خفيف، وارفع الرسالة المحددة فوقها بنفس إحداثياتها (باستخدام RenderBox.localToGlobal) عشان ما «تنطش»، واعرض شريط الإيموجي بأنيميشن متتابع (Staggered Scale).
 * عارض الصور والفيديو السريع (cached_media_image.dart + media_cache.dart): افتح الصورة من الكاش المحلي فوراً مع Hero، ودعم الـ Pinch-to-Zoom + السحب لتحت (dragDy > 140 أو velocity > 900) لإغلاق العارض، مع حفظ الصور المصغرة (Thumbnails) لتفادي إعادة التحميل والوميض.
 * مشغل الحالات (Stories Viewer): شريط تقدم علوي مقسّم بعدد الحالات، اضغط في اليسار/اليمين مع عكس الاتجاه لـ RTL للتنقل، واضغط مطوّل في أي مكان لإيقاف التايمر وإخفاء الواجهة.
 * شاشة المكالمات: حلقة نبض تتفاعل مع شدة صوت المتحدث (dBFS بنفس معادلة WaveformEngine!) + نافذة معاينة PiP تلتصق بالزوايا الأربع بقوة القصور الذاتي (Snap to Corner).
 * الإشعارات الديناميكية في الخلفية: جمّع إشعارات كل محادثة تحت chat_id واحد، واكتم إشعار المحادثة اللي المستخدم فاتحها فعلياً (activeChatId == msg.chatId)، وضيف زرارَي رد سريع وتحديد كمقروء.
سابعاً: 10 أخطاء قاتلة بتوقع فيها التطبيقات والـ AI (وممنوع إنستيك يقع فيها)
 * setState() جوه تايمر الصوت على شاشة الشات كلها: بيسقّط الفريمات من 60 لـ 20 ويسخّن الموبايل! الحل: ValueNotifier + CustomPainter(repaint: samples) زي الكود اللي فوق.
 * توليد الموجة بـ Random(): المستخدم بياخد باله في ثانيتين لما يسكت والخط لسه بيتحرك! الحل: قراءة dBFS حقيقية مع Noise Gate.
 * نسيان RTL في اتجاه السحب أو سهم الإرسال: يخلي الإلغاء بالعكس. الحل: Directionality.of(context) دايماً.
 * نداء statSync() جوه دالة .sort() أثناء تنظيف الكاش (media_cache.dart): بيعمل بطء I/O رهيب لو الكاش فيه مئات الملفات! الحل: اقرأ تواريخ الملفات مرة واحدة وحطها في Map أو Record قبل الفرز.
 * مسح ملفات الرفع الفاشلة (_failures) عند clear() في الكاش: يضيّع رسائل المستخدم اللي مستنية النت يرجع. الحل: افصل كاش التنزيل المؤقت عن طابور الرسائل المعلقة.
 * نسيان dispose() للمسجل والمؤقتات: يسيب نقطة المايك الخضراء/البرتقالية شغالة فوق في Android حتى بعد ما تقفل الشات!
 * كتابة typing وonline في جداول Postgres: بتستهلك الباقة والكوتا بسرعة جنونية. الحل: Broadcast وPresence فقط.
 * خفض حالة العلامات للخلف (مثلاً read ترجع delivered): بتحصل بسبب سباق الشبكة (Race Condition). الحل: مقارنة الرتبة (newRank > oldRank) قبل أي تحديث.
 * تجاهل قاتل البطارية في واجهات أندرويد زي Infinix XOS / MIUI: لازم تستخدم ForegroundService للرفع الطويل/المكالمات وتنبّه المستخدم لو إشعارات الخلفية متأخرة.
 * تنزيل مكتبات ضخمة لشغل بسيط: أي مكتبة موجة جاهزة بتزود حجم الـ APK وبتقيدك؛ الـ CustomPainter + Listener المدمجين في Flutter أسرع، 0KB زيادة، وتحت سيطرتك 100%.
نصائح تسرّع الشغل على إنستيك
 * قسّم المهمة لمراحل صغيرة (ممنوع تعديل 20 ملف مرة واحدة): المرحلة 1: voice_tokens + waveform_engine + Unit Tests، المرحلة 2: controller + الاختبارات، المرحلة 3: الواجهة والربط بـ chat_voice_bubble.dart، المرحلة 4: swipe_to_reply + status_ring + ticks.
 * ثبّت عقد الاختبارات (Acceptance Tests): قبل ما يقفل أي مهمة، خليه يشغّل اختبارات تتحقق من:
   * إمساك أقل من 130ms لا يُنشئ ملفاً.
   * سحب لليمين في RTL يلغي ويمسح الملف المؤقت.
   * سحب لأعلى يثبت التسجيل ويعمل Pause/Resume.
   * WaveformEngine.exportQuantized() يرجع بالضبط 48 قيمة بين 0 و100 حتى لو الإدخال فاضي أو فيه NaN.
   * MessageTicks لا ترجع أبداً من read إلى delivered.
ثامناً: برومبت جاهز تنسخه وتبعته لـ «إنستيك» فوراً
> انسخ النص ده وابعته لـ إنستيك زي ما هو:
> "إنت بتنفذ تحسينات مستوى الإنتاج في تطبيق رسايل (Flutter + Supabase، عربي RTL، ثيم OLED #030306 مع التوهج السياني #00E5FF).
> القيود الصارمة (ممنوع كسرها):
>  * ممنوع إضافة أي مكتبة خارجية جديدة — استخدم Listener وCustomPainter وValueNotifier وHapticFeedback المدمجين في Flutter، واربط الصوت بـ AudioRecorderAdapter فوق المكتبة الموجودة فعلياً في المشروع.
>  * ممنوع أي رقم بصري/زمني/إحداثي سائب برّه design_tokens (VoiceTokens).
>  * احترام RTL الكامل عبر Directionality.of(context) (السحب للإلغاء من المايك باتجاه الداخل/اليمين في العربي، وعكس سهم الإرسال والرجوع).
>  * عدم كسر أي اختبار حالي — نفّذ على مراحل وأضف اختبارات وحدة لكل منطق جديد.
>  * عدم تغيير أشكال الأيقونات القياسية (Mic / Send / Trash / Lock / Play-Pause / Ticks / Reply / Attach / Camera).
>  * الالتزام بـ 60FPS: ممنوع setState() جوه تايمر قراءة dBFS؛ اعزل الرسم بـ CustomPainter(repaint: samples).
>  * الحماية من فقدان البيانات: Optimistic UI بـ local_id + حفظ waveform كـ 48 رقم صحيح (0..100) + تثبيت التسجيل تلقائياً (locked) عند AppLifecycleState.paused أو انقطاع اللمس + عدم المساس بطابور الرفع الفاشل عند تنظيف media_cache.dart + عدم استدعاء statSync() داخل sort().
> خطة التنفيذ المطلوبة بالترتيب:
>  * المرحلة 1: افحص ملفات الشات الحالية (chat_voice_bubble.dart، media_cache.dart، cached_media_image.dart، media_service.dart وملفات design_tokens) وأعطني تقريراً مختصراً بالأماكن اللي هيتحط فيها الكود دون تكرار.
>  * المرحلة 2: أضف voice_tokens.dart وwaveform_engine.dart (قراءة dBFS حقيقية: Noise Gate -50..-5، أس 0.72، تنعيم Attack 0.65 / Release 0.25، تصدير 48 نقطة) مع Unit Tests.
>  * المرحلة 3: أضف voice_record_controller.dart (ماكينة الـ 7 حالات + Stopwatch مقاوم لتغيير الوقت + RTL + حماية الانقطاع) وvoice_composer_widgets.dart (LiveWaveformPainter + VoiceRecordButton بـ Listener يبقى بالشجرة أثناء السحب + PlaybackWaveformScrubber للفقاعة).
>  * المرحلة 4: أضف swipe_to_reply_wrapper.dart وstatus_ring_and_ticks.dart واربط كل الإعدادات والـ FeatureFlags بمفاتيحها الفعلية، وشغّل التحقق (analyze + test) وأعطني النتيجة الدقيقة بالأرقام."
> 
لو تحب الخطوة الجاية، قولي بس اسم مكتبة تسجيل الصوت الموجودة فعلياً في ملف pubspec.yaml عندك وأنا أكتبلك كود الـ AudioRecorderAdapter مربوط عليها جاهز للّصق، أو نحضّر نفس الكود الكامل لقائمة الضغط المطول والتفاعلات (message_context_overlay.dart)!
</inbound_app_chat>