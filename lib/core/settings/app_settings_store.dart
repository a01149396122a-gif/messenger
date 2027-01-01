import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../design/app_design.dart' show activeDesign, setMotionEnabled;
import '../../fx/fx_level.dart';

/// جودة تسجيل الرسالة الصوتية.
///
/// الاقتصادي 24kbps (الدقيقة ≈ ١٨٠ ك.ب) والعالي 48kbps — نفس اللي في
/// `VoiceTokens.voiceBitrateLowBps` و`voiceBitrateHighBps`.
enum VoiceBitrateMode { economy, high }

/// المصدر الوحيد للحقيقة لكل إعداد في التطبيق.
///
/// ليه كلاس واحد؟ عشان أي سويتش في الإعدادات يكون له **مفتاح صريح** ومكان
/// واحد بيتقري منه، بدل ما كل شاشة تخترع مفتاحها وتقرا الـ
/// `SharedPreferences` بنفسها. اللي بيتحفظ على الجهاز بس هو اللي هنا؛
/// اللي بيخص العلاقة بين الناس (آخر ظهور، إيصالات القراءة) مكانه السيرفر
/// في `privacy_settings`.
///
/// النمط زي `AppSettings` و`AutoDownloadSettings`: `ValueNotifier` للقراءة
/// الفورية + `SharedPreferences` للحفظ، والحفظ لو فشل بيضيّع الاختيار على
/// الجلسة دي بس (مش بيرمي استثناء على الشاشة).
///
/// كل مفتاح هنا ليه مستهلك حقيقي، ما عدا اللي مكتوب في تعليقه إنه لسه
/// من غير مستهلك: مفاتيح الصوت التلاتة (التسجيل والسماعة والتشغيل التلقائي
/// بتاعة `lib/features/chat/voice/`)، و`hidePreview` (المرآة القديمة
/// لـ`AppSettings.notificationPreview`).
class AppSettingsStore {
  AppSettingsStore._();

  static final AppSettingsStore instance = AppSettingsStore._();

  // ==================== المفاتيح ====================
  //
  // الأسماء دي هي **العقد** مع شاشة الإعدادات ومع أي إصدار جاي: ممنوع
  // تتغيّر من غير ترحيل، لأن تغيير الاسم معناه إن اختيار المستخدم يضيع.

  /// تشغيل الرسالة الصوتية اللي بعدها لما اللي شغالة تخلص.
  static const String keyAutoplayNext = 'voice.autoplay_next';

  /// تحويل الصوت للسماعة العلوية لما الموبايل يقرب من الودن.
  static const String keyEarpieceProximity = 'voice.earpiece_proximity';

  /// جودة تسجيل الصوت: `economy` أو `high`.
  static const String keyBitrateMode = 'voice.bitrate_mode';

  /// الاهتزازات التكتيكية.
  static const String keyHapticsEnabled = 'ux.haptics_enabled';

  /// تقليل الحركة.
  static const String keyReduceMotion = 'ux.reduce_motion';

  /// مفتاح الإدخال بيبعت الرسالة بدل ما ينزّل سطر جديد.
  static const String keyEnterSends = 'chat.enter_sends';

  /// تدقيق إملائي أثناء الكتابة في حقل الرسالة.
  static const String keySpellCheck = 'chat.spell_check';

  /// استبدال النص المحدد برمز تعبيري أثناء الكتابة (`:)` → 🙂).
  static const String keyEmojiReplacement = 'chat.emoji_replacement';

  /// التحميل التلقائي على بيانات الموبايل.
  static const String keyAutodownloadMobile = 'media.autodownload_mobile';

  /// التحميل التلقائي على الواي فاي.
  static const String keyAutodownloadWifi = 'media.autodownload_wifi';

  /// أقصى حجم لكاش الميديا بالميجابايت.
  static const String keyCacheMaxMb = 'media.cache_max_mb';

  /// الإشعارات الديناميكية في الخلفية (البوب-أب + كتم الشات المفتوح).
  static const String keyDynamicNotifications = 'notif.dynamic_enabled';

  /// إخفاء نص الرسالة في الإشعار.
  static const String keyHidePreview = 'notif.hide_preview';

  /// إظهار «متصل الآن» وآخر ظهور.
  static const String keyPresenceVisible = 'privacy.presence_visible';

  /// بث «بيكتب…» و«بيسجل…» للطرف التاني.
  static const String keyTypingBroadcast = 'privacy.typing_broadcast';

  /// إرسال إيصالات القراءة (الصحّين).
  static const String keyReadReceipts = 'privacy.read_receipts';

  /// اهتزاز الموبايل وقت رنين مكالمة واردة.
  static const String keyCallVibrate = 'calls.vibrate.v1';

  /// شكل إشعار المكالمة الواردة: شاشة كاملة أو شريط فوق.
  static const String keyCallNotificationStyle = 'calls.notification_style.v1';

  /// المفتاح القديم لمعاينة الإشعار (`notif_preview_v1` في `AppSettings`).
  ///
  /// بيتقرا **مرة واحدة** لو المفتاح الجديد مش موجود، عشان اختيار المستخدم
  /// القديم ما يضيعش مع الترحيل. ممنوع أي كتابة عليه من هنا بعد كده.
  static const String legacyPreviewKey = 'notif_preview_v1';

  // ==================== الافتراضيات ====================

  /// التشغيل التلقائي مفتوح: ده سلوك واتساب اللي المستخدم متعوّد عليه،
  /// ومفيش مستهلك لسه (شوف `ChatVoiceQueueController`).
  static const bool defaultAutoplayNext = true;

  /// تبديل السماعة مقفول افتراضيًا: بيقفل الشاشة، وده تصرف مفاجئ لو
  /// المستخدم ما طلبهوش.
  static const bool defaultEarpieceProximity = false;

  /// الاقتصادي افتراضيًا: نص كمية البيانات على الباقة بفرق جودة مش مسموع
  /// على سماعة موبايل.
  static const VoiceBitrateMode defaultBitrateMode = VoiceBitrateMode.economy;

  /// الاهتزاز مفتوح افتراضيًا (زي النظام).
  static const bool defaultHapticsEnabled = true;

  /// الحركة مفتوحة افتراضيًا: التطبيق معمول بحركة، واللي بيتضايق منها
  /// بيقفلها بنفسه.
  static const bool defaultReduceMotion = false;

  /// على الموبايل Enter بينزّل سطر جديد، وعلى الويب بيبعت — نفس افتراضي
  /// واتساب على السطحين. القيمة دي هي **الافتراضي الأول بس**: بعد كده
  /// المفتاح في «المحادثات» هو اللي بيحكم على كل الأسطح (شوف
  /// `ChatComposerBar.enterSendsEnabled`).
  static const bool defaultEnterSends = kIsWeb;

  /// التدقيق الإملائي مفتوح افتراضيًا: واتساب بيجي كده، واللي مش عايزه
  /// بيقفله.
  static const bool defaultSpellCheck = true;

  /// استبدال النص برمز تعبيري مفتوح افتراضيًا (نفس واتساب).
  static const bool defaultEmojiReplacement = true;

  /// البوّابة الرئيسية للتحميل التلقائي: مفتوحة افتراضيًا عشان **ما تغيّرش**
  /// سلوك `AutoDownloadSettings` الحالي (هو اللي بيحدد كل نوع ميديا على
  /// أنهي شبكة). قفلها هنا إيقاف كامل للتحميل التلقائي على الشبكة دي.
  static const bool defaultAutodownloadMobile = true;
  static const bool defaultAutodownloadWifi = true;

  /// سقف الكاش الحالي في `MediaCache` (٢٥٠ ميجا).
  static const int defaultCacheMaxMb = 250;

  /// أقل وأكبر سقف ممكن: أقل من ٥٠ ميجا بيمسح صور الشات كل شوية، وأكتر من
  /// ٢ جيجا بيبقى سقف على الورق بس.
  static const int minCacheMaxMb = 50;
  static const int maxCacheMaxMb = 2000;

  /// الإشعارات الديناميكية مفتوحة: كتم الشات المفتوح موجود بالفعل في
  /// `NotificationService`.
  static const bool defaultDynamicNotifications = true;

  /// المعاينة ظاهرة افتراضيًا: إشعار من غير نص تنبيه أعمى.
  static const bool defaultHidePreview = false;

  /// الاهتزاز مفتوح افتراضيًا: مكالمة من غير اهتزاز مش مكالمة في الجيب.
  static const bool defaultCallVibrate = true;

  /// الشاشة الكاملة افتراضيًا: ده اللي واتساب بيعمله، والمستخدم متعوّد
  /// إن المكالمة بتاخد الشاشة. الشريط اختيار لمن ما بيحبش يتقطع.
  static const CallNotificationStyle defaultCallNotificationStyle =
      CallNotificationStyle.fullScreen;

  /// الافتراضي **مخبّي** لحد ما إعدادات الخصوصية توصل من السيرفر.
  ///
  /// الاتجاه الآمن: لو التحميل اتأخر أو فشل، مانعلنش حضورنا بدل ما نعلنه
  /// والمستخدم مختار «محدش».
  static const bool defaultPresenceVisible = false;
  static const bool defaultTypingBroadcast = true;
  static const bool defaultReadReceipts = true;

  // ==================== القيم الحية ====================

  /// مستهلك: `ChatVoiceQueueController` (لسه ما اتعملش — قسم الصوت).
  final ValueNotifier<bool> autoplayNext =
      ValueNotifier<bool>(defaultAutoplayNext);

  /// مستهلك: `ProximityAudioRouter` (لسه ما اتعملش — قسم الصوت).
  final ValueNotifier<bool> earpieceProximity =
      ValueNotifier<bool>(defaultEarpieceProximity);

  /// مستهلك: `VoiceRecordController` (لسه ما اتعملش — قسم الصوت).
  final ValueNotifier<VoiceBitrateMode> bitrateMode =
      ValueNotifier<VoiceBitrateMode>(defaultBitrateMode);

  /// مستهلك: `AppHaptics.trigger` — كل اهتزاز في التطبيق.
  final ValueNotifier<bool> hapticsEnabled =
      ValueNotifier<bool>(defaultHapticsEnabled);

  /// مستهلك: `setMotionEnabled` في `design/app_design.dart` — وكل مسار
  /// حركة في التطبيق بيقرا من هناك (`activeMotion` / `motionLocked`).
  final ValueNotifier<bool> reduceMotion =
      ValueNotifier<bool>(defaultReduceMotion);

  /// مستهلك: `ChatScreen._enterSends` → `ChatComposerBar`.
  final ValueNotifier<bool> enterSends = ValueNotifier<bool>(defaultEnterSends);

  /// مستهلك: `ChatComposerBar` → `TextField.spellCheckConfiguration`.
  final ValueNotifier<bool> spellCheck = ValueNotifier<bool>(defaultSpellCheck);

  /// مستهلك: `EmojiTextReplacement` في `chat_composer_bar.dart`.
  final ValueNotifier<bool> emojiReplacement =
      ValueNotifier<bool>(defaultEmojiReplacement);

  /// مستهلك: `MediaDownloadPreferences.permits`.
  final ValueNotifier<bool> autodownloadMobile =
      ValueNotifier<bool>(defaultAutodownloadMobile);

  /// مستهلك: `MediaDownloadPreferences.permits`.
  final ValueNotifier<bool> autodownloadWifi =
      ValueNotifier<bool>(defaultAutodownloadWifi);

  /// مستهلك: `MediaCache.maxBytes` / `MediaCache.trimToBytes`.
  final ValueNotifier<int> cacheMaxMb = ValueNotifier<int>(defaultCacheMaxMb);

  /// مستهلك: `NotificationService.suppressForActiveChat`.
  final ValueNotifier<bool> dynamicNotifications =
      ValueNotifier<bool>(defaultDynamicNotifications);

  /// **لسه من غير مستهلك ولا واجهة.** المفتاح اللي الإشعارات بتقراه فعلًا
  /// هو `AppSettings.notificationPreview` (شاشة الإشعارات بتكتب فيه مباشرة
  /// و`NotificationService.visibleBody` بيقراه). المفتاح ده مرآة قديمة
  /// مابيقراهاش حد — سايبه لأنه محفوظ على أجهزة المستخدمين، ولو اتمسح
  /// بيتحوّل لـ«اختيار ضايع» من غير ترحيل.
  final ValueNotifier<bool> hidePreview =
      ValueNotifier<bool>(defaultHidePreview);

  /// مستهلك: `ChatPresenceChannel` — مش بيعلن الحضور ولا بيعرض حضور غيره.
  final ValueNotifier<bool> presenceVisible =
      ValueNotifier<bool>(defaultPresenceVisible);

  /// مستهلك: `SupabaseChatRepository.sendTypingSignal`.
  final ValueNotifier<bool> typingBroadcast =
      ValueNotifier<bool>(defaultTypingBroadcast);

  /// اهتزاز وقت رنين مكالمة واردة.
  ///
  /// مستهلك: `CallRinger.start` — بيوقف نبضة الاهتزاز لما يتقفل.
  final ValueNotifier<bool> callVibrate =
      ValueNotifier<bool>(defaultCallVibrate);

  /// شكل إشعار المكالمة الواردة.
  ///
  /// مستهلك: `CallKitService.incomingParams` — بيمرّر
  /// `isShowFullLockedScreen` للبلجن.
  final ValueNotifier<CallNotificationStyle> callNotificationStyle =
      ValueNotifier<CallNotificationStyle>(defaultCallNotificationStyle);

  /// لسه من غير مستهلك: الإيصالات بتتحكم من السيرفر
  /// (`privacy_settings.read_receipts`) لأنها لازم تتفق على كل الأجهزة.
  final ValueNotifier<bool> readReceipts =
      ValueNotifier<bool>(defaultReadReceipts);

  bool _loaded = false;
  bool _watchingDesign = false;

  /// بتتنادى مرة واحدة عند بدء التطبيق (في `main` قبل `runApp`).
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      autoplayNext.value =
          prefs.getBool(keyAutoplayNext) ?? defaultAutoplayNext;
      earpieceProximity.value =
          prefs.getBool(keyEarpieceProximity) ?? defaultEarpieceProximity;
      bitrateMode.value = _parseBitrate(prefs.getString(keyBitrateMode));
      hapticsEnabled.value =
          prefs.getBool(keyHapticsEnabled) ?? defaultHapticsEnabled;
      reduceMotion.value =
          prefs.getBool(keyReduceMotion) ?? defaultReduceMotion;
      enterSends.value = prefs.getBool(keyEnterSends) ?? defaultEnterSends;
      spellCheck.value = prefs.getBool(keySpellCheck) ?? defaultSpellCheck;
      emojiReplacement.value =
          prefs.getBool(keyEmojiReplacement) ?? defaultEmojiReplacement;
      autodownloadMobile.value =
          prefs.getBool(keyAutodownloadMobile) ?? defaultAutodownloadMobile;
      autodownloadWifi.value =
          prefs.getBool(keyAutodownloadWifi) ?? defaultAutodownloadWifi;
      cacheMaxMb.value = clampCacheMb(
        prefs.getInt(keyCacheMaxMb) ?? defaultCacheMaxMb,
      );
      dynamicNotifications.value =
          prefs.getBool(keyDynamicNotifications) ?? defaultDynamicNotifications;
      hidePreview.value = _readHidePreview(prefs);
      // presenceVisible مابقاش بيتقرا من التخزين: بيتحدد من إعداد الخصوصية
      // (PrivacyPresenceCache). بيفضل على الافتراضي الآمن (مخبّي) لحد ما
      // الإعدادات توصل.
      typingBroadcast.value =
          prefs.getBool(keyTypingBroadcast) ?? defaultTypingBroadcast;
      readReceipts.value =
          prefs.getBool(keyReadReceipts) ?? defaultReadReceipts;
      callVibrate.value = prefs.getBool(keyCallVibrate) ?? defaultCallVibrate;
      callNotificationStyle.value =
          _parseCallStyle(prefs.getString(keyCallNotificationStyle));
    } catch (_) {
      // مفيش تخزين (أول تشغيل أو بلجن مش جاهز): الافتراضيات فوق كفاية.
    }
    // الحركة بتتطبّق بعد القراءة، وبنفضل نراقب التصميم عشان تبديل الثيم
    // (اللي بيعمل نسخة تصميم جديدة) ما يرجّعش الحركة من غير ما المستخدم
    // يطلب.
    _applyMotion();
    _watchDesign();
  }

  // ==================== الحفظ ====================

  Future<void> setAutoplayNext(bool value) async {
    autoplayNext.value = value;
    await _saveBool(keyAutoplayNext, value);
  }

  Future<void> setEarpieceProximity(bool value) async {
    earpieceProximity.value = value;
    await _saveBool(keyEarpieceProximity, value);
  }

  Future<void> setBitrateMode(VoiceBitrateMode value) async {
    bitrateMode.value = value;
    await _saveString(keyBitrateMode, value.name);
  }

  Future<void> setHapticsEnabled(bool value) async {
    hapticsEnabled.value = value;
    await _saveBool(keyHapticsEnabled, value);
  }

  Future<void> setReduceMotion(bool value) async {
    reduceMotion.value = value;
    _applyMotion();
    await _saveBool(keyReduceMotion, value);
  }

  Future<void> setEnterSends(bool value) async {
    enterSends.value = value;
    await _saveBool(keyEnterSends, value);
  }

  Future<void> setSpellCheck(bool value) async {
    spellCheck.value = value;
    await _saveBool(keySpellCheck, value);
  }

  Future<void> setEmojiReplacement(bool value) async {
    emojiReplacement.value = value;
    await _saveBool(keyEmojiReplacement, value);
  }

  Future<void> setAutodownloadMobile(bool value) async {
    autodownloadMobile.value = value;
    await _saveBool(keyAutodownloadMobile, value);
  }

  Future<void> setAutodownloadWifi(bool value) async {
    autodownloadWifi.value = value;
    await _saveBool(keyAutodownloadWifi, value);
  }

  Future<void> setCacheMaxMb(int value) async {
    cacheMaxMb.value = clampCacheMb(value);
    await _saveInt(keyCacheMaxMb, cacheMaxMb.value);
  }

  Future<void> setDynamicNotifications(bool value) async {
    dynamicNotifications.value = value;
    await _saveBool(keyDynamicNotifications, value);
  }

  Future<void> setHidePreview(bool value) async {
    hidePreview.value = value;
    await _saveBool(keyHidePreview, value);
  }

  /// مرآة داخلية بس — مش إعداد بيتحفظ للمستخدم.
  ///
  /// شاشة الخصوصية هي اللي بتتحكم في الظهور، والـ`PrivacyPresenceCache` هو
  /// اللي بينادي هنا. سايبين الـsetter عشان أي كود قديم/تست يفضل شغال.
  Future<void> setPresenceVisible(bool value) async {
    presenceVisible.value = value;
    await _saveBool(keyPresenceVisible, value);
  }

  Future<void> setTypingBroadcast(bool value) async {
    typingBroadcast.value = value;
    await _saveBool(keyTypingBroadcast, value);
  }

  Future<void> setReadReceipts(bool value) async {
    readReceipts.value = value;
    await _saveBool(keyReadReceipts, value);
  }

  // ==================== أدوات ====================

  /// سقف الكاش بالبايت — اللي `MediaCache` بيقارن بيه.
  int get cacheMaxBytes => cacheMaxMb.value * 1024 * 1024;

  /// اللي `MediaCache` بينضّف لحد ما يوصل له بعد ما يعدّي السقف.
  ///
  /// ٨٠٪ من السقف مش رقم سحري: نسبة التنظيف دي هي نفس الفرق اللي كان بين
  /// ٢٥٠ و٢٠٠ ميجا في `MediaCache` الأصلي، فالتنظيف بيحصل مرة كل ٥٠ ميجا
  /// مش مع كل صورة.
  double get cacheTrimFraction => 0.8;

  int get cacheTrimBytes => (cacheMaxBytes * cacheTrimFraction).round();

  /// بيحصر السقف بين [minCacheMaxMb] و[maxCacheMaxMb].
  static int clampCacheMb(int value) {
    if (value < minCacheMaxMb) return minCacheMaxMb;
    if (value > maxCacheMaxMb) return maxCacheMaxMb;
    return value;
  }

  static CallNotificationStyle _parseCallStyle(String? raw) {
    if (raw == CallNotificationStyle.banner.name) {
      return CallNotificationStyle.banner;
    }
    return defaultCallNotificationStyle;
  }

  static VoiceBitrateMode _parseBitrate(String? raw) {
    if (raw == VoiceBitrateMode.high.name) return VoiceBitrateMode.high;
    return defaultBitrateMode;
  }

  /// `hide_preview` الجديد، وإلا المفتاح القديم مقلوبًا.
  ///
  /// القديم كان اسمه `notificationPreview` (المعاينة ظاهرة = true)، والجديد
  /// `hide_preview` (النص مخفي = true)، فالقيمة بتتقلب وقت الترحيل.
  static bool _readHidePreview(SharedPreferences prefs) {
    final stored = prefs.getBool(keyHidePreview);
    if (stored != null) return stored;
    final legacy = prefs.getBool(legacyPreviewKey);
    if (legacy != null) return !legacy;
    return defaultHidePreview;
  }

  void _applyMotion() {
    setMotionEnabled(!reduceMotion.value);
    // مفتاح «تقليل الحركة» هو مصدر الحقيقة للحركة، فلازم يوصّل
    // بالصمّام كمان مش بالـdesign بس. شغّال = الحركة تقف خالص
    // (مش تخف)؛ مقفول = الحركة الكاملة.
    Fx.set(reduceMotion.value ? FxLevel.off : FxLevel.full);
  }

  /// تبديل الثيم بيعمل نسخة `AppDesign` جديدة (و`motionEnabled` فيها true)،
  /// فبنرجّع اختيار المستخدم بعد أي تبديل بدل ما يضيع.
  void _watchDesign() {
    if (_watchingDesign) return;
    _watchingDesign = true;
    activeDesign.addListener(_reassertMotion);
  }

  void _reassertMotion() {
    if (activeDesign.value.motionEnabled == !reduceMotion.value) return;
    setMotionEnabled(!reduceMotion.value);
  }

  Future<void> setCallVibrate(bool value) async {
    callVibrate.value = value;
    await _saveBool(keyCallVibrate, value);
  }

  Future<void> setCallNotificationStyle(CallNotificationStyle value) async {
    callNotificationStyle.value = value;
    await _saveString(keyCallNotificationStyle, value.name);
  }

  Future<void> _saveBool(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {
      // الجلسة دي بس
    }
  }

  Future<void> _saveInt(String key, int value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(key, value);
    } catch (_) {
      // الجلسة دي بس
    }
  }

  Future<void> _saveString(String key, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } catch (_) {
      // الجلسة دي بس
    }
  }

  /// للاختبارات: ترجيع الافتراضيات وفتح الباب لتحميل تاني.
  @visibleForTesting
  void resetForTest() {
    _loaded = false;
    autoplayNext.value = defaultAutoplayNext;
    earpieceProximity.value = defaultEarpieceProximity;
    bitrateMode.value = defaultBitrateMode;
    hapticsEnabled.value = defaultHapticsEnabled;
    reduceMotion.value = defaultReduceMotion;
    enterSends.value = defaultEnterSends;
    spellCheck.value = defaultSpellCheck;
    emojiReplacement.value = defaultEmojiReplacement;
    autodownloadMobile.value = defaultAutodownloadMobile;
    autodownloadWifi.value = defaultAutodownloadWifi;
    cacheMaxMb.value = defaultCacheMaxMb;
    dynamicNotifications.value = defaultDynamicNotifications;
    hidePreview.value = defaultHidePreview;
    presenceVisible.value = defaultPresenceVisible;
    callVibrate.value = defaultCallVibrate;
    callNotificationStyle.value = defaultCallNotificationStyle;
    typingBroadcast.value = defaultTypingBroadcast;
    readReceipts.value = defaultReadReceipts;
    setMotionEnabled(!defaultReduceMotion);
  }
}

/// شكل إشعار المكالمة الواردة.
///
/// `fullScreen`: شاشة كاملة فوق القفل (زي واتساب).
/// `banner`: شريط فوق الشاشة، والمستخدم يفتح المكالمة بنفسه.
enum CallNotificationStyle { fullScreen, banner }
