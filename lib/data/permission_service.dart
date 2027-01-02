import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الأذونات اللي التطبيق بيطلبها في لحظتها.
///
/// جهات الاتصال مش هنا عن قصد: ليها مسارها القديم (ContactsConsent +
/// FlutterContacts) لأنها إذن بيتطلب من شاشة الإعدادات بموافقة صريحة.
enum AppPermission { notifications, microphone, photos, camera }

/// حالة الإذن زي ما نظام التشغيل شايفها.
enum PermissionState { granted, denied, permanentlyDenied }

/// نتيجة محاولة التأكد من إذن — الشاشات بتتصرف على أساسها.
enum PermissionOutcome {
  /// الإذن متفعّل.
  granted,

  /// المستخدم رفض دلوقتي، وينفع نسأل تاني في وقت لاحق.
  denied,

  /// مقفول نهائيًا: النظام مش هيعرض الحوار تاني، والحل إعدادات التطبيق.
  blocked,

  /// مفيش منصة (اختبار أو جهاز مش أندرويد) — بنسكت من غير أي حوار.
  unsupported,
}

/// معلومات الجهاز اللي محتاجينها عشان نعرف شاومي.
class DeviceVendor {
  const DeviceVendor({
    required this.manufacturer,
    required this.brand,
    required this.sdkInt,
  });

  final String manufacturer;
  final String brand;
  final int sdkInt;

  static const DeviceVendor unknown =
      DeviceVendor(manufacturer: '', brand: '', sdkInt: 0);

  /// شاومي / ريد مي / بوكو — نفس الشركة ونفس قيود الـ MIUI.
  bool get isXiaomi {
    final name = '$manufacturer $brand'.toLowerCase();
    return name.contains('xiaomi') ||
        name.contains('redmi') ||
        name.contains('poco');
  }
}

/// واجهة المنصة. موجودة عشان الخدمة تتختبر من غير جهاز ولا قناة native.
abstract class PermissionGateway {
  Future<PermissionState> status(AppPermission permission);
  Future<PermissionState> request(AppPermission permission);
  Future<void> openAppSettings();
  Future<void> openNotificationSettings();
  Future<bool> openAutostartSettings();
  Future<DeviceVendor> deviceVendor();
  /// null = مش عارفين: فشل القراءة أو منصة مش بتدعم السؤال.
  Future<bool?> isIgnoringBatteryOptimizations();
  Future<void> requestIgnoreBatteryOptimizations();
}

/// التنفيذ الحقيقي: قناة `messenger/permissions` في MainActivity.kt.
class PlatformPermissionGateway implements PermissionGateway {
  const PlatformPermissionGateway({this.statusTimeout = _callTimeout});

  /// مهلة قراءة الحالة. القناة الأصلية موجودة على أندرويد بس؛ على أي منصة
  /// تانية الرد ما بيجيش خالص، وقراءة من غير مهلة بتخلّي كل مسار بيطلب
  /// إذن (المعرض/الملفات/الكاميرا) معلّق للأبد من غير أي رسالة.
  final Duration statusTimeout;

  static const MethodChannel _channel = MethodChannel('messenger/permissions');

  /// حوار إذن النظام ممكن يقعد مفتوح؛ مش عايزين Future معلّق للأبد.
  static const Duration _callTimeout = Duration(seconds: 90); // design-lint: ok (مؤقت أو مهلة، مش حركة)

  static String _name(AppPermission permission) {
    switch (permission) {
      case AppPermission.notifications:
        return 'notifications';
      case AppPermission.microphone:
        return 'microphone';
      case AppPermission.photos:
        return 'photos';
      case AppPermission.camera:
        return 'camera';
    }
  }

  static PermissionState _parse(String? raw) {
    switch (raw) {
      case 'granted':
        return PermissionState.granted;
      case 'permanentlyDenied':
        return PermissionState.permanentlyDenied;
      default:
        return PermissionState.denied;
    }
  }

  @override
  Future<PermissionState> status(AppPermission permission) async {
    final raw = await _channel
        .invokeMethod<String>('status', <String, dynamic>{
          'permission': _name(permission),
        })
        .timeout(statusTimeout);
    return _parse(raw);
  }

  @override
  Future<PermissionState> request(AppPermission permission) async {
    final raw = await _channel
        .invokeMethod<String>('request', <String, dynamic>{
          'permission': _name(permission),
        })
        .timeout(_callTimeout);
    return _parse(raw);
  }

  @override
  Future<void> openAppSettings() async {
    await _channel.invokeMethod<bool>('openAppSettings');
  }

  @override
  Future<void> openNotificationSettings() async {
    await _channel.invokeMethod<bool>('openNotificationSettings');
  }

  @override
  Future<bool> openAutostartSettings() async {
    final opened = await _channel.invokeMethod<bool>('openAutostart');
    return opened ?? false;
  }

  @override
  Future<DeviceVendor> deviceVendor() async {
    final map = await _channel.invokeMapMethod<String, dynamic>('deviceInfo');
    if (map == null) return DeviceVendor.unknown;
    return DeviceVendor(
      manufacturer: '${map['manufacturer'] ?? ''}',
      brand: '${map['brand'] ?? ''}',
      sdkInt: (map['sdk'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<bool?> isIgnoringBatteryOptimizations() async {
    try {
      return await FlutterForegroundTask.isIgnoringBatteryOptimizations;
    } catch (_) {
      // مش عارفين: «false» هنا كانت بتقول للمستخدم إن التحسين مفعّل وهو مش
      // بالضرورة — الفرق بين «مش مستثنى» و«مش قادرين نقرا» مهم.
      return null;
    }
  }

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {
    await FlutterForegroundTask.requestIgnoreBatteryOptimization();
  }
}

/// خدمة واحدة لكل الأذونات.
///
/// القواعد اللي بتطبّقها:
/// - الإذن بيتطلب في لحظته، مش كله مرة واحدة عند الدخول.
/// - قبل الطلب فيه شرح قصير بالعربي، وبيتعرض مرة واحدة لكل إذن.
/// - «مرفوض نهائيًا» بيتخزن، فمفيش طلب تاني ولا إزعاج — بنوجّه للإعدادات.
/// - لو المستخدم رجّع الإذن من الإعدادات، الحالة بتتحدّث لوحدها.
class PermissionService {
  PermissionService({
    PermissionGateway? gateway,
    Future<SharedPreferences> Function()? preferences,
  })  : _gateway = gateway ?? const PlatformPermissionGateway(),
        _preferences = preferences ?? SharedPreferences.getInstance;

  static final PermissionService _real = PermissionService();

  /// استبدال للاختبارات بس — عشان تتغطى مسارات الواجهة اللي بتتكلم مع
  /// الأذونات (رسالة الرفض وزر «الإعدادات» مثلًا) من غير ما تلمس المنصة.
  ///
  /// مقفول في نسخة الإصدار: `kReleaseMode` ثابت وقت الترجمة، فالفرع ده
  /// بيتشال بالكامل من الـrelease. مفيش طريقة تستبدل الخدمة في نسخة بتتوزّع.
  @visibleForTesting
  static PermissionService? debugInstance;

  /// النسخة اللي التطبيق بيستخدمها. الاختبارات بتعمل نسخة لوحدها.
  static PermissionService get instance =>
      (!kReleaseMode && debugInstance != null) ? debugInstance! : _real;

  final PermissionGateway _gateway;
  final Future<SharedPreferences> Function() _preferences;

  static const String _askedPrefix = 'perm_asked_v1_';
  static const String _blockedPrefix = 'perm_blocked_v1_';

  /// الأذونات اللي قراءة حالتها فشلت (خطأ عابر من القناة).
  ///
  /// لازم نفرّق بين «منصة مش بتقول الحالة» (الويب/اختبار) وبين «القراءة
  /// فشلت دلوقتي»: الاتنين بيرجّعوا null، لكن التاني مش سبب كافٍ نقفل
  /// الإذن أو نقول إن المنصة مش مدعومة.
  final Set<AppPermission> _readFailed = <AppPermission>{};

  /// آخر قراءة للإذن ده فشلت بخطأ، مش إن المنصة مش بتقول الحالة.
  bool readFailed(AppPermission permission) =>
      _readFailed.contains(permission);

  /// الحالة الحالية، أو null لو مفيش منصة ترد (اختبار/جهاز مش أندرويد).
  Future<PermissionState?> status(AppPermission permission) async {
    // الويب ماعندهاش قناة أذونات أصلية: المتصفح هو اللي بيسأل المستخدم وقت
    // الفتح نفسه. قبل كده كنا بنستنى رد قناة `messenger/permissions` اللي
    // مش موجودة، فالتدفق كله (المعرض/الملفات/الكاميرا) كان بيقف صامت.
    if (kIsWeb) return null;
    try {
      final state = await _gateway.status(permission);
      _readFailed.remove(permission);
      return state;
    } on UnimplementedError {
      // المنصة نفسها مش بتعرف الحالة (الويب/اختبار): ده مش فشل قراءة.
      _readFailed.remove(permission);
      return null;
    } on MissingPluginException {
      _readFailed.remove(permission);
      return null;
    } on TimeoutException {
      // المنصة ساكتة خالص (قناة مش موجودة على المنصة دي): ده مش «فشل قراءة»
      // عابر، فمش بنعرض حوار «حاول تاني» ولا بنقفل الإذن — بنكمّل كأن
      // المنصة مش بتدعم السؤال، زي الويب بالظبط.
      _readFailed.remove(permission);
      return null;
    } catch (_) {
      // خطأ عابر من القناة: المستدعي لازم يفرّقه عن «منصة مش مدعومة».
      _readFailed.add(permission);
      return null;
    }
  }

  /// هل فيه منصة بتفهم الأذونات؟ (في الاختبارات لأ.)
  ///
  /// مش بتحسم من قراءة الإشعارات لوحدها: لو القراءة دي فشلت بخطأ عابر،
  /// بنجرّب إذن تاني قبل ما نقول إن المنصة مش مدعومة — وإلا شاشة الأذونات
  /// تفضّى وتحذير «مش قادرين نقرأ» يختفي.
  Future<bool> get supported async {
    final notifications = await status(AppPermission.notifications);
    if (notifications != null) return true;
    if (!readFailed(AppPermission.notifications)) return false;
    // باقي الأذونات: لو واحد ردّ، المنصة موجودة.
    return await status(AppPermission.photos) != null ||
        await status(AppPermission.camera) != null;
  }

  Future<int> askedCount(AppPermission permission) async {
    final prefs = await _preferences();
    return prefs.getInt('$_askedPrefix${permission.name}') ?? 0;
  }

  Future<bool> hasAsked(AppPermission permission) async =>
      await askedCount(permission) > 0;

  Future<bool> isBlocked(AppPermission permission) async {
    final prefs = await _preferences();
    return prefs.getBool('$_blockedPrefix${permission.name}') ?? false;
  }

  /// عام: بيتنادى من شرح الإذن على المنصات اللي مش بتقول الحالة.
  Future<void> markAsked(AppPermission permission) => _markAsked(permission);

  /// بيمسح علامة «مقفول نهائيًا» — لما الحالة تبقى granted من برّه
  /// (شرح الإذن أو إعدادات النظام) الخدمة لازم ترجع طبيعية.
  Future<void> markUnblocked(AppPermission permission) =>
      _setBlocked(permission, false);

  Future<void> _markAsked(AppPermission permission) async {
    final prefs = await _preferences();
    final key = '$_askedPrefix${permission.name}';
    await prefs.setInt(key, (prefs.getInt(key) ?? 0) + 1);
  }

  Future<void> _setBlocked(AppPermission permission, bool blocked) async {
    final prefs = await _preferences();
    await prefs.setBool('$_blockedPrefix${permission.name}', blocked);
  }

  /// العداد بيترجع صفر لما الإذن يتفعّل: إذن اتفعّل وبعدين اتقفل من
  /// إعدادات النظام لازم يبدأ من أول وجديد، مش يتحسب رفضه الجديد رقم ٣.
  Future<void> _clearAsked(AppPermission permission) async {
    final prefs = await _preferences();
    await prefs.remove('$_askedPrefix${permission.name}');
  }

  /// بيتنادى لما المستخدم يرجع من إعدادات النظام: لو الإذن اتفعّل بنمسح
  /// علامة «مرفوض نهائيًا» عشان الخدمة ترجع طبيعية.
  Future<PermissionState?> refresh(AppPermission permission) async {
    final state = await status(permission);
    if (state == PermissionState.granted) {
      await markGranted(permission);
    } else if (state == PermissionState.denied) {
      // `denied` من القناة معناه إن `shouldShowRequestPermissionRationale`
      // رجع true — يعني النظام لسه هيعرض الحوار (MainActivity.statusOf).
      // علامة «مقفول نهائيًا» القديمة بقت غلط، والمستخدم غيّر الإذن من
      // إعدادات النظام لـ«اسأل كل مرة».
      await _setBlocked(permission, false);
    }
    return state;
  }

  /// الإذن بقى مفعّل: مفيش قفل، والعداد بيبدأ من الصفر.
  Future<void> markGranted(AppPermission permission) async {
    await _setBlocked(permission, false);
    await _clearAsked(permission);
  }

  /// قلب الخدمة: بتتأكد من الإذن، وبتطلبه لو ينفع، وبترجّع النتيجة.
  ///
  /// [allowRequest] = false معناها «شوف الحالة بس» من غير ما نطلب.
  Future<PermissionOutcome> ensure(
    AppPermission permission, {
    bool allowRequest = true,
  }) async {
    final current = await status(permission);
    if (current == null) return PermissionOutcome.unsupported;
    if (current == PermissionState.granted) {
      await markGranted(permission);
      return PermissionOutcome.granted;
    }
    if (await isBlocked(permission)) return PermissionOutcome.blocked;
    // «مرفوض نهائيًا» من غير ما نكون سألنا قبل كده معناه «لسه ما سألناش».
    if (current == PermissionState.permanentlyDenied &&
        await hasAsked(permission)) {
      await _setBlocked(permission, true);
      return PermissionOutcome.blocked;
    }
    if (!allowRequest) return PermissionOutcome.denied;

    PermissionState after;
    try {
      after = await _gateway.request(permission);
    } catch (_) {
      return PermissionOutcome.denied;
    }
    await _markAsked(permission);

    if (after == PermissionState.granted) {
      await markGranted(permission);
      return PermissionOutcome.granted;
    }
    // أندرويد بيسكت بعد رفضين: تاني مرة بقى مفيش حوار، فبنعتبرها نهائية.
    final asked = await askedCount(permission);
    if (after == PermissionState.permanentlyDenied || asked >= 2) {
      await _setBlocked(permission, true);
      return PermissionOutcome.blocked;
    }
    return PermissionOutcome.denied;
  }

  /// إذن الكاميرا قبل أي فتح لكاميرا النظام.
  ///
  /// الكاميرا معلنة في المانيفست (بتیجي من بلجن المكالمات)، وأندرويد
  /// بيرفض استدعاء كاميرا النظام لو التطبيق معلنها ولسه ما خدش الإذن.
  Future<bool> ensureCamera() async {
    final current = await status(AppPermission.camera);
    // منصة مش بتقول الحالة (الويب أو اختبار): المتصفح بيسأل لوحده.
    if (current == null) return true;
    final outcome = await ensure(AppPermission.camera);
    return outcome == PermissionOutcome.granted;
  }

  /// فتح إعدادات التطبيق (أو إعدادات إشعاراته تحديدًا).
  Future<void> openSettings({bool notifications = false}) async {
    try {
      if (notifications) {
        await _gateway.openNotificationSettings();
      } else {
        await _gateway.openAppSettings();
      }
    } catch (_) {
      // لو فشل، مفيش حاجة تانية نعملها
    }
  }

  Future<DeviceVendor> deviceVendor() async {
    try {
      return await _gateway.deviceVendor();
    } catch (_) {
      return DeviceVendor.unknown;
    }
  }

  /// فتح شاشة Autostart بتاعة الشركة المصنّعة (شاومي وغيرها).
  /// بيرجع false لو الجهاز مش فاتحها، وساعتها بنقول للمستخدم يفتحها بنفسه.
  Future<bool> openAutostartSettings() async {
    try {
      return await _gateway.openAutostartSettings();
    } catch (_) {
      return false;
    }
  }


  /// null = مش عارفين (فشل قراءة أو منصة مش بتدعم السؤال).
  Future<bool?> isIgnoringBatteryOptimizations() async {
    try {
      return await _gateway.isIgnoringBatteryOptimizations();
    } catch (_) {
      return null;
    }
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    try {
      // من غير مهلة، نافذة النظام اللي ما بترجعش بتسيب المستقبل معلّق
      // للأبد والشاشة فاضلة «بيتطلب».
      await _gateway
          .requestIgnoreBatteryOptimizations()
          .timeout(const Duration(seconds: 30)); // design-lint: ok (مهلة، مش حركة)
    } catch (_) {
      // رفض النظام مش مشكلة: التطبيق شغال
    }
  }
}
