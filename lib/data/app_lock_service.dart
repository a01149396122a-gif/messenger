import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../design/numerals.dart';
import 'wall_clock.dart';

/// قفل التطبيق: رقم سري + بصمة، بفترة سماح، وحالة بتعيش بعد ما النظام يقتل
/// التطبيق.
///
/// ليه الخدمة دي في `data` مش في الواجهة؟ لأن القفل مش شاشة بس: نفس الحالة
/// بيقراها مسار الإشعارات (عشان النص يفضل مخفي والتطبيق مقفول)، والبوابة
/// اللي فوق كل الشاشات، وإعدادات الخصوصية. مصدر واحد للحقيقة أحسن من نسخة
/// في كل شاشة.
///
/// الأمان هنا على قد اللي بيحمي فعلاً:
/// - الرقم السري بيتخزن **هاش** (PBKDF2-HMAC-SHA256 + ملح عشوائي لكل جهاز)،
///   مش الرقم نفسه.
/// - الملف نفسه في تخزين التطبيق الخاص (ما بيتقراش من تطبيق تاني على جهاز
///   مش متجذر).
/// - المحاولات الغلط بتتباطأ بعد كل خمس محاولات، والعدّاد بيتحفظ — فإعادة
///   تشغيل التطبيق مش بتفتح المحاولات من الأول.
/// - الحالة (مقفول/مفتوح) في الذاكرة، فقتل التطبيق معناه قفل عند الفتح.
class AppLockService {
  AppLockService._();

  static final AppLockService instance = AppLockService._();

  // مفاتيح التخزين — كلها بإصدار عشان أي تغيير في الشكل ما يقراش بيانات
  // قديمة غلط.
  static const String _enabledKey = 'app_lock_enabled_v1';
  static const String _hashKey = 'app_lock_hash_v1';
  static const String _saltKey = 'app_lock_salt_v1';
  static const String _iterKey = 'app_lock_iter_v1';
  static const String _bioKey = 'app_lock_biometric_v1';
  static const String _graceKey = 'app_lock_grace_v1';
  static const String _failCountKey = 'app_lock_fail_count_v1';
  static const String _failAtKey = 'app_lock_fail_at_v1';
  static const String _ownerKey = 'app_lock_owner_v1';

  /// ٣٠ ألف دورة: بتخلي تجربة الأرقام واحد واحد على الجهاز بطيئة، وبتاخد
  /// جزء من الثانية في الفتح العادي.
  static const int _iterations = 30000;

  /// أقل طول مقبول للرقم السري.
  static const int minPinLength = 4;
  static const int maxPinLength = 8;

  /// عدد المحاولات قبل ما نبدأ نستنى.
  static const int freeAttempts = 5;

  /// فترات السماح المتاحة في الإعدادات.
  static const List<Duration> graceOptions = <Duration>[
    Duration.zero,
    Duration(minutes: 1), // design-lint: ok — فترة سماح القفل، مش مدة حركة
    Duration(minutes: 5), // design-lint: ok — فترة سماح القفل، مش مدة حركة
    Duration(minutes: 15), // design-lint: ok — فترة سماح القفل، مش مدة حركة
  ];

  static const Duration defaultGrace = Duration(minutes: 1); // design-lint: ok — فترة سماح القفل، مش مدة حركة

  /// هل القفل متسجّل على الجهاز ده؟
  final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  /// مقفول دلوقتي؟ (بيفضل false لو القفل نفسه مقفول من الإعدادات)
  final ValueNotifier<bool> locked = ValueNotifier<bool>(false);

  /// فتح بالبصمة مفعّل من الإعدادات (وبصمة متاحة على الجهاز).
  final ValueNotifier<bool> biometricEnabled = ValueNotifier<bool>(false);

  /// فترة السماح: لو رجعت للتطبيق قبل ما تخلص، مش بنقفل.
  final ValueNotifier<Duration> grace = ValueNotifier<Duration>(defaultGrace);

  /// آخر مرة كان التطبيق في المقدمة (في الذاكرة بس — كفاية لحساب الفترة).
  DateTime? _leftAt;

  /// آخر خطأ في المحاولات: عدّاد ووقت آخر محاولة غلط.
  int _failCount = 0;
  DateTime? _lastFailAt;

  bool _loaded = false;

  /// هل الجهاز فيه بصمة متاحة ومتسجلة؟ (بيتحدث عند الفتح/الإعدادات)
  final ValueNotifier<bool> biometricAvailable = ValueNotifier<bool>(false);

  /// بيتحقن في الاختبارات عشان نشغّل منطق القفل من غير بصمة حقيقية.
  @visibleForTesting
  Future<bool> Function()? biometricOverride;

  final LocalAuthentication _localAuth = LocalAuthentication();

  bool get isLocked => enabled.value && locked.value;

  /// مفتاح القفل محتاج رقم سري متسجل.
  bool get hasPin => _hash != null && _salt != null;

  String? _hash;
  String? _salt;
  int _iter = _iterations;

  /// الحساب اللي فعّل القفل على الجهاز ده.
  String? _ownerUid;

  /// بتحمّل الحالة من التخزين. بتتنادى قبل `runApp` عشان أول إطار ما يبانش
  /// فيه محتوى التطبيق قبل القفل.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _hash = prefs.getString(_hashKey);
      _salt = prefs.getString(_saltKey);
      _iter = prefs.getInt(_iterKey) ?? _iterations;
      final on = prefs.getBool(_enabledKey) ?? false;
      // لو القفل متسجل من غير رقم (ملف اتلف أو نسخة قديمة)، بنعتبره مقفول
      // بدل ما نحبس المستخدم قدام شاشة مش هتفتح أبدًا.
      enabled.value = on && hasPin;
      biometricEnabled.value = prefs.getBool(_bioKey) ?? false;
      final graceSeconds = prefs.getInt(_graceKey);
      grace.value = graceSeconds == null
          ? defaultGrace
          : Duration(seconds: graceSeconds);
      _ownerUid = prefs.getString(_ownerKey);
      _failCount = prefs.getInt(_failCountKey) ?? 0;
      final failAt = prefs.getInt(_failAtKey);
      _lastFailAt =
          failAt == null ? null : DateTime.fromMillisecondsSinceEpoch(failAt);
      // الفتح دايمًا مقفول عند الإقلاع: قتل التطبيق مش بيفتحه.
      locked.value = enabled.value;
    } catch (_) {
      // مفيش تخزين: التطبيق شغال عادي من غير قفل
    }
    unawaited(refreshBiometricAvailability());
  }

  /// صاحب الرقم السري: الحساب اللي فعّل القفل على الجهاز ده.
  ///
  /// الجهاز ممكن يتسجّل عليه حساب تاني (خروج ودخول بحساب مختلف)، والقفل
  /// بتاع الحساب الأول كان بيفضل شغال ويطلب رقم مش بتاع اللي داخل. هنا
  /// القفل بيتصفّر لما الحساب يختلف — مفيش محتوى بيبان، واللي داخل بيستخدم
  /// «نسيت الرقم السري» بباسورد حسابه.
  Future<void> bindAccount(String? uid) async {
    if (uid == null || uid.isEmpty) return;
    if (_ownerUid == uid) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_ownerKey);
      if (stored == null || stored.isEmpty || stored == uid) {
        await prefs.setString(_ownerKey, uid);
        _ownerUid = uid;
        return;
      }
      // حساب مختلف عن صاحب القفل: بنشيل القفل كله.
      await prefs.setBool(_enabledKey, false);
      await prefs.remove(_hashKey);
      await prefs.remove(_saltKey);
      await prefs.remove(_bioKey);
      await prefs.setInt(_failCountKey, 0);
      await prefs.remove(_failAtKey);
      await prefs.setString(_ownerKey, uid);
      _hash = null;
      _salt = null;
      _failCount = 0;
      _lastFailAt = null;
      _ownerUid = uid;
      enabled.value = false;
      locked.value = false;
      biometricEnabled.value = false;
    } catch (_) {
      // مفيش تخزين: مفيش قفل أصلًا
    }
  }

  /// بترجّع الخدمة لحالتها الأولى — للاختبارات بس.
  @visibleForTesting
  Future<void> resetForTest() async {
    _loaded = false;
    _hash = null;
    _salt = null;
    _iter = _iterations;
    _failCount = 0;
    _lastFailAt = null;
    _leftAt = null;
    _ownerUid = null;
    enabled.value = false;
    locked.value = false;
    biometricEnabled.value = false;
    biometricAvailable.value = false;
    grace.value = defaultGrace;
    biometricOverride = null;
    // الحقن ميفضلش مسجّل بعد التصفير: حقن شغّال في الإنتاج = PIN ضعيف
    // ومحدش هيلاحظ.
    hashOverride = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    } catch (_) {
      // تجاهل
    }
  }

  /// بتمسح الحالة من الذاكرة بس (التخزين زي ما هو) — بتحاكي إعادة تشغيل
  /// التطبيق: نفس الملفات، خدمة جديدة.
  @visibleForTesting
  Future<void> resetForTestKeepPrefs() async {
    _loaded = false;
    _hash = null;
    _salt = null;
    _iter = _iterations;
    _failCount = 0;
    _lastFailAt = null;
    _leftAt = null;
    _ownerUid = null;
    enabled.value = false;
    locked.value = false;
    biometricEnabled.value = false;
    biometricAvailable.value = false;
    grace.value = defaultGrace;
  }

  /// هل البصمة متاحة على الجهاز دلوقتي؟
  Future<bool> refreshBiometricAvailability() async {
    _probeCancelled = false;
    if (kIsWeb) {
      biometricAvailable.value = false;
      return false;
    }
    // الحقن بيتحترم هنا كمان: الاختبارات بتحط biometricOverride عشان تشغّل
    // منطق القفل من غير بصمة حقيقية، والنداء المباشر للبلجن بيفضل معلّق
    // (القناة مش موجودة في التست) وبيمنع الاختبار من إنه يخلص.
    final Future<bool> Function()? override = biometricOverride;
    if (override != null) {
      try {
        final available = await override();
        biometricAvailable.value = available;
        return available;
      } catch (_) {
        biometricAvailable.value = false;
        return false;
      }
    }
    try {
      // مهلة: بلجن بيعلّق (منصة مش مدعومة أو قناة مقطوعة) مش المفروض يحبس
      // فحص الإتاحة للأبد — القفل بيفضل شغّال بالرقم السري في كل الأحوال،
      // والمستخدم كان بيشوف شاشة قفل معلّقة من غير سبب واضح.
      final supported = await _probe(_localAuth.isDeviceSupported);
      // canCheckBiometrics خاصية بترجع Future، مش دالة.
      final canCheck = await _probe(() => _localAuth.canCheckBiometrics);
      final available = supported && canCheck;
      biometricAvailable.value = available;
      return available;
    } catch (_) {
      biometricAvailable.value = false;
      return false;
    }
  }

  /// مؤقت المهلة ملكنا، مش ملك `Future.timeout`.
  ///
  /// السبب: `Future.timeout` بيعمل مؤقت جوّاه مفيش طريقة نلغيه. لو البلجن
  /// ما ردّش (قناة مقطوعة أو منصة مش مدعومة) والمستخدم قفل الشاشة قبل ما
  /// المهلة تخلص، المؤقت بيفضل حيّ بعد ما الشجرة اتشالت — «A Timer is still
  /// pending» في التستات، ومؤقت ميت في الإنتاج. هنا بنملكه وبنلغيه.
  Timer? _probeTimer;
  Completer<bool>? _probeCompleter;
  /// الشاشة اتقفلت في نص الفحص: الفحص اللي لسه بادئ ما يعملش مؤقت جديد.
  bool _probeCancelled = false;

  /// إلغاء أي مهلة فحص بصمة شغالة (الشاشة بتناديها في `dispose`).
  void cancelPendingProbe() {
    _probeCancelled = true;
    _probeTimer?.cancel();
    _probeTimer = null;
    final Completer<bool>? pending = _probeCompleter;
    _probeCompleter = null;
    if (pending != null && !pending.isCompleted) pending.complete(false);
  }

  /// استدعاء بلجن البصمة بمهلة بإيدينا: بيرجع false لو ما ردّش في الوقت.
  Future<bool> _probe(Future<bool> Function() call) {
    if (_probeCancelled) return Future<bool>.value(false);
    final Completer<bool> completer = Completer<bool>();
    _probeTimer?.cancel();
    _probeCompleter = completer;
    _probeTimer = Timer(_biometricProbeTimeout, () {
      if (!completer.isCompleted) completer.complete(false);
    });
    call().then(
      (bool value) {
        if (!completer.isCompleted) completer.complete(value);
      },
      onError: (Object _) {
        if (!completer.isCompleted) completer.complete(false);
      },
    );
    return completer.future.whenComplete(() {
      _probeTimer?.cancel();
      _probeTimer = null;
      if (identical(_probeCompleter, completer)) _probeCompleter = null;
    });
  }

  /// أقصى وقت نستناه لبلجن البصمة قبل ما نعتبره مش متاح.
  static const Duration _biometricProbeTimeout =
      Duration(seconds: 2); // design-lint: ok (مهلة بلجن، مش حركة)

  /// بيسجّل رقم سري ويفعّل القفل. الرقم نفسه مش بيتخزن.
  Future<void> enableWithPin(String pin) async {
    final salt = _randomSalt();
    final hash = await _computeHash(pin, salt, _iterations);
    _salt = base64Encode(salt);
    _hash = base64Encode(hash);
    _iter = _iterations;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_saltKey, _salt!);
    await prefs.setString(_hashKey, _hash!);
    await prefs.setInt(_iterKey, _iter);
    await prefs.setBool(_enabledKey, true);
    if (_ownerUid != null) await prefs.setString(_ownerKey, _ownerUid!);
    await prefs.setInt(_failCountKey, 0);
    await prefs.remove(_failAtKey);
    _failCount = 0;
    _lastFailAt = null;
    enabled.value = true;
    locked.value = false;
  }

  /// بيغيّر الرقم السري (بعد التحقق من القديم في الشاشة).
  Future<void> changePin(String pin) => enableWithPin(pin);

  /// بيفصل القفل. بيتنادى بعد التحقق من الرقم السري أو كلمة سر الحساب.
  Future<void> disableLock() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, false);
    await prefs.remove(_hashKey);
    await prefs.remove(_saltKey);
    // البصمة بتتشال مع القفل: كانت بتفضل متسجّلة، فأول ما المستخدم
    // يفعّل رقم سري جديد بعد شهور البصمة ترجع شغالة من غير ما يطلبها،
    // والمفتاح في الإعدادات يبان مفتوح والقفل مقفول.
    await prefs.setBool(_bioKey, false);
    biometricEnabled.value = false;
    await prefs.setInt(_failCountKey, 0);
    await prefs.remove(_failAtKey);
    _hash = null;
    _salt = null;
    _failCount = 0;
    _lastFailAt = null;
    enabled.value = false;
    locked.value = false;
  }

  Future<void> setBiometricEnabled(bool value) async {
    biometricEnabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_bioKey, value);
  }

  Future<void> setGrace(Duration value) async {
    grace.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_graceKey, value.inSeconds);
  }

  /// كام ثانية باقية قبل ما يسمح بمحاولة تانية؟ (صفر = مسموح)
  int get cooldownSeconds {
    final last = _lastFailAt;
    if (last == null || _failCount < freeAttempts) return 0;
    final wait = _waitFor(_failCount);
    // `WallClock` مش `DateTime.now`: المستخدم يقدر يقدّم ساعة الجهاز
    // للأمام فيتخطى الـcooldown كله (٥ محاولات كل ٣٠ ثانية، وتصاعد
    // لحد ١٠ دقايق). الساعة دي بتتجاهل القفزات الكبيرة، وبترجع للساعة
    // الحقيقية في الحالة العادية — يعني بعد إعادة التشغيل المقارنة
    // بالوقت المحفوظ على القرص بتفضل صحيحة.
    final passed = WallClock.now().difference(last);
    final left = wait.inSeconds - passed.inSeconds;
    return left > 0 ? left : 0;
  }

  static Duration _waitFor(int fails) {
    // ٥ محاولات مجانية، وبعدها ٣٠ ثانية، بتتضاعف لحد ١٠ دقايق.
    final over = fails - freeAttempts;
    if (over < 0) return Duration.zero;
    final seconds = 30 * pow(2, over.clamp(0, 5)).toInt();
    return Duration(seconds: seconds.clamp(30, 600));
  }

  /// محاولة فتح بالرقم السري.
  Future<UnlockResult> unlockWithPin(String pin) async {
    if (!enabled.value) {
      locked.value = false;
      return UnlockResult.success;
    }
    if (cooldownSeconds > 0) {
      return UnlockResult.cooldown(cooldownSeconds);
    }
    final ok = await verifyPin(pin);
    if (ok) {
      await _clearFailures();
      locked.value = false;
      return UnlockResult.success;
    }
    await _recordFailure();
    return UnlockResult.wrongPin(attemptsLeft: _attemptsLeft());
  }

  /// فحص الرقم السري من غير ما يفتح القفل (لتغيير الإعدادات مثلًا).
  ///
  /// بقت async لأن الحساب اتنقل لـisolate تاني (شوف `_hashPinAsync`).
  Future<bool> verifyPin(String pin) async {
    final salt = _salt;
    final hash = _hash;
    if (salt == null || hash == null) return false;
    final expected = base64Decode(hash);
    final actual = await _computeHash(pin, base64Decode(salt), _iter);
    // مقارنة ثابتة الوقت: الفرق في التوقيت ما يقولش للمهاجم كام بايت صح.
    if (actual.length != expected.length) return false;
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }

  int _attemptsLeft() {
    final left = freeAttempts - _failCount;
    return left > 0 ? left : 0;
  }

  Future<void> _recordFailure() async {
    _failCount++;
    // نفس الساعة اللي بنقيس بيها (شوف `cooldownSeconds`).
    _lastFailAt = WallClock.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_failCountKey, _failCount);
      await prefs.setInt(_failAtKey, _lastFailAt!.millisecondsSinceEpoch);
    } catch (_) {
      // في الذاكرة كفاية للجلسة دي
    }
  }

  Future<void> _clearFailures() async {
    _failCount = 0;
    _lastFailAt = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_failCountKey, 0);
      await prefs.remove(_failAtKey);
    } catch (_) {
      // تجاهل
    }
  }

  /// فتح بالبصمة. بيرجع false لو الجهاز مش بيدعمها أو المستخدم لغى.
  Future<UnlockResult> unlockWithBiometrics() async {
    if (!enabled.value) {
      locked.value = false;
      return UnlockResult.success;
    }
    final override = biometricOverride;
    bool ok;
    if (override != null) {
      ok = await override();
    } else {
      if (kIsWeb) return UnlockResult.unavailable;
      try {
        ok = await _localAuth.authenticate(
          localizedReason: 'افتح رسايل ببصمة إيدك',
          options: const AuthenticationOptions(
            biometricOnly: true,
            stickyAuth: true,
            useErrorDialogs: true,
          ),
        );
      } catch (_) {
        return UnlockResult.unavailable;
      }
    }
    if (ok) {
      await _clearFailures();
      locked.value = false;
      return UnlockResult.success;
    }
    return UnlockResult.cancelled;
  }

  /// فتح بدون رقم: بعد ما المستخدم يثبت كلمة سر حسابه (مسار الاسترجاع).
  Future<void> unlockAfterReauth() async {
    await _clearFailures();
    locked.value = false;
  }

  /// قفل فوري (من الإعدادات، بعد الخروج، أو من بند «قفل التطبيق» في
  /// قايمة المحادثات).
  ///
  /// بيرجّع `false` لو القفل نفسه مش متفعّل أو مفيش رقم سري متسجّل، عشان
  /// الشاشة تقول للمستخدم يفعّله الأول بدل ما البند يعمل حاجة من غير ما
  /// يقول ليه. النداءات القديمة اللي مش بتقرا النتيجة مابتتأثرش.
  bool lockNow() {
    if (!enabled.value || !hasPin) return false;
    locked.value = true;
    return true;
  }

  /// التطبيق خرج من المقدمة: بنحتفظ بالوقت عشان نحسب فترة السماح.
  void didPause() {
    _leftAt = DateTime.now();
  }

  /// رجع للمقدمة: بنقفل لو عدّت فترة السماح.
  void didResume() {
    if (!enabled.value) {
      locked.value = false;
      return;
    }
    final leftAt = _leftAt;
    _leftAt = null;
    if (leftAt == null) return;
    if (locked.value) return;
    if (DateTime.now().difference(leftAt) >= grace.value) {
      locked.value = true;
    }
  }

  // ================= التشفير =================

  static List<int> _randomSalt() {
    final rnd = Random.secure();
    return List<int>.generate(16, (_) => rnd.nextInt(256));
  }

  /// نفس الحساب بس برة الـUI isolate.
  ///
  /// PBKDF2 بـ٣٠ ألف دورة بياخد في حدود ١٠٠–٣٠٠ مللي ثانية على الموبايل،
  /// وده كان بيتنفّذ على الـUI isolate فبيجمّد الشاشة عند كل فتح أو تغيير
  /// رقم سري. `compute` بينقله لـisolate تاني؛ على الويب مفيش isolates
  /// فبيرجع ينفّذ على نفس الخيط (نفس السلوك القديم، من غير كسر).
  static Future<List<int>> _hashPinAsync(
    String pin,
    List<int> salt,
    int iterations,
  ) =>
      compute(_hashPinEntry, <Object>[pin, salt, iterations]);

  /// بديل حساب الـhash — للاختبارات بس.
  ///
  /// `compute` بينفّذ في isolate تاني، ومفيش حد بيضخّ له رسايل جوه zone
  /// التست، فكل تست بيفعّل قفل أو يفتحه كان بيعلّق للأبد (وبيقتل الرن كله
  /// بعد مهلة الـjob، مش بيفشل). الحقن بيخلي التست يشغّل منطق القفل الحقيقي
  /// بحساب رخيص. `null` = الحساب الحقيقي.
  @visibleForTesting
  Future<List<int>> Function(String pin, List<int> salt, int iterations)?
      hashOverride;

  Future<List<int>> _computeHash(String pin, List<int> salt, int iterations) {
    final Future<List<int>> Function(String, List<int>, int)? override =
        hashOverride;
    if (override != null) return override(pin, salt, iterations);
    return _hashPinAsync(pin, salt, iterations);
  }

  static List<int> _hashPin(String pin, List<int> salt, int iterations) {
    final password = utf8.encode(pin);
    final hmac = Hmac(sha256, password);
    final out = <int>[];
    var block = 1;
    while (out.length < 32) {
      final blockBytes = <int>[
        ...salt,
        (block >> 24) & 0xff,
        (block >> 16) & 0xff,
        (block >> 8) & 0xff,
        block & 0xff,
      ];
      var u = hmac.convert(blockBytes).bytes;
      final acc = List<int>.from(u);
      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < acc.length; j++) {
          acc[j] ^= u[j];
        }
      }
      out.addAll(acc);
      block++;
    }
    return out.sublist(0, 32);
  }

  /// بيرجّع وصف فترة السماح بالعربي للعرض في الإعدادات.
  static String graceLabel(Duration value) {
    if (value == Duration.zero) return 'فورًا';
    if (value.inMinutes < 60) return 'بعد ${Ar.number(value.inMinutes)} دقيقة';
    return 'بعد ${Ar.number(value.inHours)} ساعة';
  }
}

/// نتيجة محاولة فتح.
class UnlockResult {
  const UnlockResult._(this.status, {this.attemptsLeft = 0, this.waitSeconds = 0});

  final UnlockStatus status;
  final int attemptsLeft;
  final int waitSeconds;

  static const UnlockResult success = UnlockResult._(UnlockStatus.success);
  static const UnlockResult cancelled = UnlockResult._(UnlockStatus.cancelled);
  static const UnlockResult unavailable = UnlockResult._(UnlockStatus.unavailable);

  factory UnlockResult.wrongPin({required int attemptsLeft}) =>
      UnlockResult._(UnlockStatus.wrongPin, attemptsLeft: attemptsLeft);

  factory UnlockResult.cooldown(int seconds) =>
      UnlockResult._(UnlockStatus.cooldown, waitSeconds: seconds);

  bool get isSuccess => status == UnlockStatus.success;
}

enum UnlockStatus { success, wrongPin, cooldown, cancelled, unavailable }

/// مدخل الـisolate — لازم يكون top-level عشان `compute` يلاقيه.
List<int> _hashPinEntry(List<Object> args) => AppLockService._hashPin(
      args[0] as String,
      args[1] as List<int>,
      args[2] as int,
    );
