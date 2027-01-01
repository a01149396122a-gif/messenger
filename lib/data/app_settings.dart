import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../design/numerals.dart';
import '../core/settings/app_settings_store.dart';

/// إعدادات التطبيق اللي بتتحفظ على الجهاز بس (مش على السيرفر):
/// الإشعارات (نغمة/اهتزاز/معاينة)، حجم الخط، وعدّاد استهلاك الشبكة.
///
/// ليه محلية؟ دي تفضيلات الجهاز نفسه: نغمة الإشعار مالهاش معنى على السيرفر،
/// وحجم الخط بيخص الشاشة اللي قدامك. اللي بيخص خصوصيتك بين الناس
/// (آخر ظهور/الصورة/النبذة/علامات القراءة) مكانه السيرفر — انظر
/// `PrivacySettings` و`privacy_settings` في الداتابيز.
class AppSettings {
  AppSettings._();

  static final AppSettings instance = AppSettings._();

  static const String _soundKey = 'notif_sound_v1';
  static const String _vibrateKey = 'notif_vibrate_v1';
  static const String _textScaleKey = 'chat_text_scale_v1';
  static const String _networkKey = 'net_bytes_v1';
  static const String _videoOriginalKey = 'video_original_v1';
  static const String _imageOriginalKey = 'image_original_v1';
  static const String _pushDiagKey = 'push_diag_v1';

  /// كتابة عدّاد الشبكة على القرص مجمّعة، مش مع كل ملف بينزل.
  ///
  /// `SharedPreferences` بيعيد كتابة الملف كله + `fsync` في كل `setInt`،
  /// والملف بيوصل ~٠.٩ م.ب. تنزيل عشرين صورة ورا بعض كان يعني عشرين كتابة
  /// على نفس الملف، و`MediaCache` بيستنى الكتابة دي جوه `writeTimeout` (٣
  /// ثواني) قبل ما يكمّل — يعني تعليق كتابة الكاش.
  static const Duration networkFlushDelay = Duration(seconds: 15);
  Timer? _networkFlushTimer;

  /// `false` في التستات (`test/flutter_test_config.dart`): الكتابة فورية
  /// ومن غير مؤقت، فمفيش `Timer` معلّق بعد قفل الشجرة.
  @visibleForTesting
  static bool batchNetworkFlush = true;
  bool _networkDirty = false;
  Future<void>? _flushInFlight;

  /// نغمة الإشعار.
  final ValueNotifier<bool> notificationSound = ValueNotifier<bool>(true);

  /// اهتزاز الإشعار.
  final ValueNotifier<bool> notificationVibrate = ValueNotifier<bool>(true);

  /// إظهار نص الرسالة في الإشعار.
  ///
  /// الافتراضي **مفتوح**: إشعار بيقول «رسالة جديدة» بس، من غير اسم ولا
  /// نص، مش إشعار — ده تنبيه أعمى. اللي عايز يخفي المحتوى بيقفلها من
  /// الإعدادات، وساعتها الإشعار بيقول اسم المرسل بس، والنص بيبان لما
  /// التطبيق يبقى مفتوح ومفيش قفل.
  final ValueNotifier<bool> _notificationPreview = ValueNotifier<bool>(true);

  /// إظهار نص الرسالة في الإشعار — مرآة لمفتاح `notif.hide_preview` في
  /// [AppSettingsStore] (مقلوب: هنا true = المعاينة ظاهرة).
  ///
  /// المفتاح القديم `notif_preview_v1` بيتقرا مرة واحدة وقت الترحيل جوه
  /// الستور، فاختيار المستخدم اللي قبل الترحيل بيفضل شغال.
  ValueNotifier<bool> get notificationPreview => _notificationPreview;

  /// مقياس حجم الخط (1.0 = عادي).
  final ValueNotifier<double> textScale = ValueNotifier<double>(1.0);

  /// إجمالي البايتات اللي نزلت من الشبكة (ميديا)، من آخر تصفير.
  final ValueNotifier<int> networkBytes = ValueNotifier<int>(0);

  /// بعت الفيديو بجودته الأصلية بدل ما يتضغط لـ720p قبل الرفع.
  /// الافتراضي مقفول: الضغط بيوفّر نت ومساحة بفرق مش ملحوظ على الموبايل.
  final ValueNotifier<bool> videoOriginalQuality = ValueNotifier<bool>(false);

  /// نفس الحاجة للصور: الافتراضي إن الصورة بتتصغّر وتتحول WebP قبل الرفع،
  /// والمفتاح ده بيبدأ شيت الإرسال على «الجودة الأصلية».
  final ValueNotifier<bool> imageOriginalQuality = ValueNotifier<bool>(false);
  /// قياس تأخير الإشعارات (وقت الإرسال من السيرفر → وقت الاستقبال على الجهاز).
  /// مقفول افتراضيًا: بيسجّل رقم واحد لكل إشعار، من غير أي طلب شبكة.
  /// بناء تجريبي يقدر يفتحه من الأول بـ --dart-define=PUSH_DIAGNOSTICS=true
  static const bool _pushDiagDefault = bool.fromEnvironment('PUSH_DIAGNOSTICS');
  final ValueNotifier<bool> pushDiagnostics =
      ValueNotifier<bool>(_pushDiagDefault);

  /// الأحجام المتاحة في الإعدادات.
  static const List<double> textScaleOptions = <double>[0.9, 1.0, 1.15, 1.3];

  static String textScaleLabel(double scale) {
    if (scale <= 0.92) return 'صغير';
    if (scale >= 1.28) return 'أكبر';
    if (scale >= 1.12) return 'كبير';
    return 'عادي';
  }

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      notificationSound.value = prefs.getBool(_soundKey) ?? true;
      notificationVibrate.value = prefs.getBool(_vibrateKey) ?? true;
      await AppSettingsStore.instance.load();
      _bindPreviewToStore();
      textScale.value = _clampScale(prefs.getDouble(_textScaleKey) ?? 1.0);
      networkBytes.value = prefs.getInt(_networkKey) ?? 0;
      videoOriginalQuality.value = prefs.getBool(_videoOriginalKey) ?? false;
      imageOriginalQuality.value = prefs.getBool(_imageOriginalKey) ?? false;
      pushDiagnostics.value =
          prefs.getBool(_pushDiagKey) ?? _pushDiagDefault;
    } catch (_) {
      // مفيش تخزين: الافتراضيات فوق كفاية.
    }
  }

  Future<void> setNotificationSound(bool value) async {
    notificationSound.value = value;
    await _saveBool(_soundKey, value);
  }

  Future<void> setNotificationVibrate(bool value) async {
    notificationVibrate.value = value;
    await _saveBool(_vibrateKey, value);
  }

  Future<void> setNotificationPreview(bool value) async {
    _notificationPreview.value = value;
    await AppSettingsStore.instance.setHidePreview(!value);
  }

  /// بيربط المرآة بمفتاح الستور: أي تغيير من أي مكان (شاشة، بوش، اختبار)
  /// بيوصل للـ notifier اللي `NotificationService` بيقرا منه.
  void _bindPreviewToStore() {
    final store = AppSettingsStore.instance;
    _notificationPreview.value = !store.hidePreview.value;
    store.hidePreview.removeListener(_syncPreviewFromStore);
    store.hidePreview.addListener(_syncPreviewFromStore);
  }

  void _syncPreviewFromStore() {
    _notificationPreview.value =
        !AppSettingsStore.instance.hidePreview.value;
  }

  Future<void> setPushDiagnostics(bool value) async {
    pushDiagnostics.value = value;
    await _saveBool(_pushDiagKey, value);
  }

  Future<void> setVideoOriginalQuality(bool value) async {
    videoOriginalQuality.value = value;
    await _saveBool(_videoOriginalKey, value);
  }

  Future<void> setImageOriginalQuality(bool value) async {
    imageOriginalQuality.value = value;
    await _saveBool(_imageOriginalKey, value);
  }

  Future<void> setTextScale(double value) async {
    textScale.value = _clampScale(value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_textScaleKey, textScale.value);
    } catch (_) {
      // الجلسة دي بس
    }
  }

  /// بينادي عليها `MediaCache` بعد كل تنزيل ناجح.
  ///
  /// العدّاد في الذاكرة بيتحدّث فورًا (الواجهة بتقرا منه)، والقرص بيتكتب
  /// مرة واحدة بعد [networkFlushDelay] أو عند [flushNetworkBytes].
  Future<void> addNetworkBytes(int bytes) async {
    if (bytes <= 0) return;
    networkBytes.value = networkBytes.value + bytes;
    _networkDirty = true;
    if (!batchNetworkFlush) {
      // في التستات: كتابة فورية بدل مؤقت. مؤقت شغّال بعد ما الشجرة تتقفل
      // بيكسر `!timersPending` في أي تست بينزّل صورة، والمؤقت مش جزء من
      // السلوك اللي بنقيسه — التجميع تحسين أداء على القرص بس.
      unawaited(flushNetworkBytes());
      return;
    }
    _networkFlushTimer ??= Timer(networkFlushDelay, () {
      _networkFlushTimer = null;
      unawaited(flushNetworkBytes());
    });
  }

  /// بيلغي مؤقت تجميع العدّاد من غير ما يكتب.
  ///
  /// مؤقت شغّال بعد ما الشجرة تتقفل بيكسر `!timersPending` في كل تست بيفتح
  /// شات وينزّل صورة. الإنتاج مش متأثر (الـ`paused` بينادي
  /// [flushNetworkBytes] اللي بيلغي المؤقت)، لكن التستات محتاجة إلغاء صريح
  /// في `tearDown`.
  @visibleForTesting
  void cancelPendingFlush() {
    _networkFlushTimer?.cancel();
    _networkFlushTimer = null;
  }

  /// بيكتب العدّاد على القرص دلوقتي (بيتنادى عند `paused` وقبل أي قراءة
  /// محتاجة رقمه بعد إعادة فتح التطبيق).
  ///
  /// كتابة واحدة شغّالة في أي وقت: النداءات المتزامنة بتاخد نفس الـfuture
  /// بدل ما تفتح كتابات متوازية — كتابة قديمة كانت تقدر تخلص بعد أحدث
  /// وتكتب رقم أقدم على القرص.
  Future<void> flushNetworkBytes() {
    _networkFlushTimer?.cancel();
    _networkFlushTimer = null;
    if (!_networkDirty) {
      return _flushInFlight ?? Future<void>.value();
    }
    return _flushInFlight ??= _runNetworkFlush();
  }

  Future<void> _runNetworkFlush() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      while (_networkDirty) {
        // القيمة بتتقرا بعد ما الكتابة اللي قبلها خلصت، فاللي يتكتب دايمًا
        // الأحدث — وأي زيادة جديدة أثناء الكتابة بتتعالج في اللفة اللي بعدها.
        _networkDirty = false;
        final int snapshot = networkBytes.value;
        await prefs.setInt(_networkKey, snapshot);
      }
    } catch (_) {
      // الكتابة فشلت: بنعيد المحاولة في الدفعة اللي بعدها.
      _networkDirty = true;
    } finally {
      _flushInFlight = null;
    }
  }

  Future<void> resetNetworkBytes() async {
    networkBytes.value = 0;
    // بنستنى أي كتابة شغّالة الأول، وبعدين بنكتب الصفر — وإلا كانت كتابة
    // قديمة ممكن تكتب رقم قديم بعد التصفير.
    final Future<void>? running = _flushInFlight;
    if (running != null) await running;
    _networkDirty = true;
    await flushNetworkBytes();
  }

  Future<void> _saveBool(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {
      // الجلسة دي بس
    }
  }

  static double _clampScale(double value) {
    if (value < 0.8) return 0.8;
    if (value > 1.5) return 1.5;
    return value;
  }

  /// تنسيق الحجم بالعربي: ٩٦٠ ك.ب / ١٢.٤ م.ب.
  static String formatBytes(int bytes) {
    if (bytes <= 0) return 'صفر';
    if (bytes < 1024) return '${Ar.number(bytes)} بايت';
    if (bytes < 1024 * 1024) {
      return '${Ar.number((bytes / 1024).round())} ك.ب';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${Ar.digits((bytes / (1024 * 1024)).toStringAsFixed(1))} م.ب';
    }
    return '${Ar.digits((bytes / (1024 * 1024 * 1024)).toStringAsFixed(2))} ج.ب';
  }
}
