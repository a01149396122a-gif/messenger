import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الأذونات اللي التطبيق بيطلبها في لحظتها.
///
/// جهات الاتصال مش هنا عن قصد: ليها مسارها القديم (ContactsConsent +
/// FlutterContacts) لأنها إذن بيتطلب من شاشة الإعدادات بموافقة صريحة.
enum AppPermission { notifications, microphone, photos }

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
  Future<bool> isIgnoringBatteryOptimizations();
  Future<void> requestIgnoreBatteryOptimizations();
}

/// التنفيذ الحقيقي: قناة `messenger/permissions` في MainActivity.kt.
class PlatformPermissionGateway implements PermissionGateway {
  const PlatformPermissionGateway();

  static const MethodChannel _channel = MethodChannel('messenger/permissions');

  /// حوار إذن النظام ممكن يقعد مفتوح؛ مش عايزين Future معلّق للأبد.
  static const Duration _callTimeout = Duration(seconds: 90);

  static String _name(AppPermission permission) {
    switch (permission) {
      case AppPermission.notifications:
        return 'notifications';
      case AppPermission.microphone:
        return 'microphone';
      case AppPermission.photos:
        return 'photos';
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
    final raw = await _channel.invokeMethod<String>('status', <String, dynamic>{
      'permission': _name(permission),
    });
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
  Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      return await FlutterForegroundTask.isIgnoringBatteryOptimizations;
    } catch (_) {
      return false;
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

  /// النسخة اللي التطبيق بيستخدمها. الاختبارات بتعمل نسخة لوحدها.
  static final PermissionService instance = PermissionService();

  final PermissionGateway _gateway;
  final Future<SharedPreferences> Function() _preferences;

  static const String _askedPrefix = 'perm_asked_v1_';
  static const String _blockedPrefix = 'perm_blocked_v1_';
  static const String _xiaomiGuideKey = 'xiaomi_guide_seen_v1';

  /// الحالة الحالية، أو null لو مفيش منصة ترد (اختبار/جهاز مش أندرويد).
  Future<PermissionState?> status(AppPermission permission) async {
    try {
      return await _gateway.status(permission);
    } catch (_) {
      return null;
    }
  }

  /// هل فيه منصة بتفهم الأذونات؟ (في الاختبارات لأ.)
  Future<bool> get supported async =>
      await status(AppPermission.notifications) != null;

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

  Future<void> _markAsked(AppPermission permission) async {
    final prefs = await _preferences();
    final key = '$_askedPrefix${permission.name}';
    await prefs.setInt(key, (prefs.getInt(key) ?? 0) + 1);
  }

  Future<void> _setBlocked(AppPermission permission, bool blocked) async {
    final prefs = await _preferences();
    await prefs.setBool('$_blockedPrefix${permission.name}', blocked);
  }

  /// بيتنادى لما المستخدم يرجع من إعدادات النظام: لو الإذن اتفعّل بنمسح
  /// علامة «مرفوض نهائيًا» عشان الخدمة ترجع طبيعية.
  Future<PermissionState?> refresh(AppPermission permission) async {
    final state = await status(permission);
    if (state == PermissionState.granted) {
      await _setBlocked(permission, false);
    }
    return state;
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
      await _setBlocked(permission, false);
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
      await _setBlocked(permission, false);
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
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الأذونات اللي التطبيق بيطلبها في لحظتها.
///
/// جهات الاتصال مش هنا عن قصد: ليها مسارها القديم (ContactsConsent +
/// FlutterContacts) لأنها إذن بيتطلب من شاشة الإعدادات بموافقة صريحة.
enum AppPermission { notifications, microphone, photos }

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
  Future<bool> isIgnoringBatteryOptimizations();
  Future<void> requestIgnoreBatteryOptimizations();
}

/// التنفيذ الحقيقي: قناة `messenger/permissions` في MainActivity.kt.
class PlatformPermissionGateway implements PermissionGateway {
  const PlatformPermissionGateway();

  static const MethodChannel _channel = MethodChannel('messenger/permissions');

  /// حوار إذن النظام ممكن يقعد مفتوح؛ مش عايزين Future معلّق للأبد.
  static const Duration _callTimeout = Duration(seconds: 90);

  static String _name(AppPermission permission) {
    switch (permission) {
      case AppPermission.notifications:
        return 'notifications';
      case AppPermission.microphone:
        return 'microphone';
      case AppPermission.photos:
        return 'photos';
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
    final raw = await _channel.invokeMethod<String>('status', <String, dynamic>{
      'permission': _name(permission),
    });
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
  Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      return await FlutterForegroundTask.isIgnoringBatteryOptimizations;
    } catch (_) {
      return false;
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

  /// النسخة اللي التطبيق بيستخدمها. الاختبارات بتعمل نسخة لوحدها.
  static final PermissionService instance = PermissionService();

  final PermissionGateway _gateway;
  final Future<SharedPreferences> Function() _preferences;

  static const String _askedPrefix = 'perm_asked_v1_';
  static const String _blockedPrefix = 'perm_blocked_v1_';
  static const String _xiaomiGuideKey = 'xiaomi_guide_seen_v1';

  /// الحالة الحالية، أو null لو مفيش منصة ترد (اختبار/جهاز مش أندرويد).
  Future<PermissionState?> status(AppPermission permission) async {
    try {
      return await _gateway.status(permission);
    } catch (_) {
      return null;
    }
  }

  /// هل فيه منصة بتفهم الأذونات؟ (في الاختبارات لأ.)
  Future<bool> get supported async =>
      await status(AppPermission.notifications) != null;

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

  Future<void> _markAsked(AppPermission permission) async {
    final prefs = await _preferences();
    final key = '$_askedPrefix${permission.name}';
    await prefs.setInt(key, (prefs.getInt(key) ?? 0) + 1);
  }

  Future<void> _setBlocked(AppPermission permission, bool blocked) async {
    final prefs = await _preferences();
    await prefs.setBool('$_blockedPrefix${permission.name}', blocked);
  }

  /// بيتنادى لما المستخدم يرجع من إعدادات النظام: لو الإذن اتفعّل بنمسح
  /// علامة «مرفوض نهائيًا» عشان الخدمة ترجع طبيعية.
  Future<PermissionState?> refresh(AppPermission permission) async {
    final state = await status(permission);
    if (state == PermissionState.granted) {
      await _setBlocked(permission, false);
    }
    return state;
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
      await _setBlocked(permission, false);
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
      await _setBlocked(permission, false);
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

  /// شاشة توجيه شاومي بتظهر مرة واحدة، وللمستخدمين اللي على شاومي بس.
  Future<bool> shouldShowXiaomiGuide() async {
    final vendor = await deviceVendor();
    if (!vendor.isXiaomi) return false;
    final prefs = await _preferences();
    return prefs.getBool(_xiaomiGuideKey) != true;
  }

  Future<void> markXiaomiGuideSeen() async {
    final prefs = await _preferences();
    await prefs.setBool(_xiaomiGuideKey, true);
  }

  Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      return await _gateway.isIgnoringBatteryOptimizations();
    } catch (_) {
      return false;
    }
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    try {
      await _gateway.requestIgnoreBatteryOptimizations();
    } catch (_) {
      // رفض النظام مش مشكلة: التطبيق شغال
    }
  }
}
      return await _gateway.openAutostartSettings();
    } catch (_) {
      return false;
    }
  }

  /// شاشة توجيه شاومي بتظهر مرة واحدة، وللمستخدمين اللي على شاومي بس.
  Future<bool> shouldShowXiaomiGuide() async {
    final vendor = await deviceVendor();
    if (!vendor.isXiaomi) return false;
    final prefs = await _preferences();
    return prefs.getBool(_xiaomiGuideKey) != true;
  }

  Future<void> markXiaomiGuideSeen() async {
    final prefs = await _preferences();
    await prefs.setBool(_xiaomiGuideKey, true);
  }

  Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      return await _gateway.isIgnoringBatteryOptimizations();
    } catch (_) {
      return false;
    }
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    try {
      await _gateway.requestIgnoreBatteryOptimizations();
    } catch (_) {
      // رفض النظام مش مشكلة: التطبيق شغال
    }
  }
}
