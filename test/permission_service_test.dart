import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// منصة وهمية: بتسجّل كل نداء، وبتتحكم في إجابة النظام.
class _FakeGateway implements PermissionGateway {
  _FakeGateway({
    this.current = PermissionState.denied,
    this.answer = PermissionState.denied,
    this.vendor = DeviceVendor.unknown,
  });

  PermissionState current;
  PermissionState answer;
  DeviceVendor vendor;
  bool unsupported = false;
  bool autostartOpens = true;
  bool ignoringBattery = false;

  int statusCalls = 0;
  int requestCalls = 0;
  int appSettingsCalls = 0;
  int notificationSettingsCalls = 0;
  int autostartCalls = 0;
  int batteryRequests = 0;

  void _guard() {
    if (unsupported) throw MissingPluginException('no platform');
  }

  @override
  Future<PermissionState> status(AppPermission permission) async {
    _guard();
    statusCalls++;
    return current;
  }

  @override
  Future<PermissionState> request(AppPermission permission) async {
    _guard();
    requestCalls++;
    current = answer;
    return answer;
  }

  @override
  Future<void> openAppSettings() async {
    appSettingsCalls++;
  }

  @override
  Future<void> openNotificationSettings() async {
    notificationSettingsCalls++;
  }

  @override
  Future<bool> openAutostartSettings() async {
    autostartCalls++;
    return autostartOpens;
  }

  @override
  Future<DeviceVendor> deviceVendor() async {
    _guard();
    return vendor;
  }

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => ignoringBattery;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {
    batteryRequests++;
    ignoringBattery = true;
  }
}

PermissionService _service(_FakeGateway gateway) =>
    PermissionService(gateway: gateway);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('إذن مفتوح: بيرجع granted من غير ما يطلب حاجة', () async {
    final gateway = _FakeGateway(current: PermissionState.granted);
    final service = _service(gateway);

    expect(await service.ensure(AppPermission.notifications),
        PermissionOutcome.granted);
    expect(gateway.requestCalls, 0);
  });

  test('أول رفض: denied، وتاني رفض: blocked، ومفيش طلب تالت', () async {
    final gateway = _FakeGateway(
      current: PermissionState.denied,
      answer: PermissionState.denied,
    );
    final service = _service(gateway);

    expect(await service.ensure(AppPermission.microphone),
        PermissionOutcome.denied);
    expect(gateway.requestCalls, 1);

    expect(await service.ensure(AppPermission.microphone),
        PermissionOutcome.blocked);
    expect(gateway.requestCalls, 2);

    // مرفوض نهائيًا: مفيش إزعاج تاني
    expect(await service.ensure(AppPermission.microphone),
        PermissionOutcome.blocked);
    expect(gateway.requestCalls, 2);
    expect(await service.isBlocked(AppPermission.microphone), isTrue);
  });

  test('النظام بيقول مرفوض نهائيًا من أول مرة: بنسأل مرة واحدة وبعدين blocked',
      () async {
    final gateway = _FakeGateway(
      current: PermissionState.permanentlyDenied,
      answer: PermissionState.permanentlyDenied,
    );
    final service = _service(gateway);

    // لسه ما سألناش: «مرفوض نهائيًا» هنا معناه «لسه محصلش طلب»
    expect(await service.ensure(AppPermission.photos),
        PermissionOutcome.blocked);
    expect(gateway.requestCalls, 1);
    expect(await service.ensure(AppPermission.photos),
        PermissionOutcome.blocked);
    expect(gateway.requestCalls, 1);
  });

  test('«مرفوض نهائيًا» بيتخزن ويبقى معروف بعد إعادة تشغيل الخدمة', () async {
    final gateway = _FakeGateway(
      current: PermissionState.denied,
      answer: PermissionState.denied,
    );
    final first = _service(gateway);
    await first.ensure(AppPermission.notifications);
    await first.ensure(AppPermission.notifications);
    expect(await first.isBlocked(AppPermission.notifications), isTrue);

    // نسخة جديدة (زي ما التطبيق اتقفل واتفتح)
    final second = _service(_FakeGateway(current: PermissionState.denied));
    expect(await second.ensure(AppPermission.notifications),
        PermissionOutcome.blocked);
  });

  test('لو المستخدم فعّل الإذن من الإعدادات، العلامة بتتشال', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'perm_blocked_v1_notifications': true,
    });
    final gateway = _FakeGateway(current: PermissionState.granted);
    final service = _service(gateway);

    expect(await service.refresh(AppPermission.notifications),
        PermissionState.granted);
    expect(await service.isBlocked(AppPermission.notifications), isFalse);
    expect(await service.ensure(AppPermission.notifications),
        PermissionOutcome.granted);
  });

  test('من غير منصة (اختبار/جهاز مش أندرويد) بنرجع unsupported من غير كسر',
      () async {
    final gateway = _FakeGateway()..unsupported = true;
    final service = _service(gateway);

    expect(await service.ensure(AppPermission.notifications),
        PermissionOutcome.unsupported);
    expect(await service.supported, isFalse);
    expect(gateway.requestCalls, 0);
  });

  test('كل إذن بيتحسب لوحده: قبول الميكروفون مش بيفتح الإشعارات', () async {
    final gateway = _FakeGateway(current: PermissionState.denied);
    final service = _service(gateway);

    gateway.answer = PermissionState.granted;
    expect(await service.ensure(AppPermission.microphone),
        PermissionOutcome.granted);

    gateway.answer = PermissionState.denied;
    gateway.current = PermissionState.denied;
    expect(await service.ensure(AppPermission.notifications),
        PermissionOutcome.denied);
    expect(await service.isBlocked(AppPermission.microphone), isFalse);
  });

  test('تمييز شاومي من اسم الشركة أو البراند', () {
    const xiaomi = DeviceVendor(manufacturer: 'Xiaomi', brand: 'Redmi', sdkInt: 34);
    const poco = DeviceVendor(manufacturer: 'Xiaomi', brand: 'POCO', sdkInt: 33);
    const samsung = DeviceVendor(manufacturer: 'samsung', brand: 'samsung', sdkInt: 34);
    const empty = DeviceVendor.unknown;

    expect(xiaomi.isXiaomi, isTrue);
    expect(poco.isXiaomi, isTrue);
    expect(samsung.isXiaomi, isFalse);
    expect(empty.isXiaomi, isFalse);
  });

  test('شاشة توجيه شاومي بتظهر مرة واحدة لشاومي بس', () async {
    final gateway = _FakeGateway(
      vendor: const DeviceVendor(
        manufacturer: 'Xiaomi',
        brand: 'Redmi',
        sdkInt: 34,
      ),
    );
    final service = _service(gateway);

    expect(await service.shouldShowXiaomiGuide(), isTrue);
    await service.markXiaomiGuideSeen();
    expect(await service.shouldShowXiaomiGuide(), isFalse);
  });

  test('جهاز مش شاومي: مفيش شاشة توجيه', () async {
    final gateway = _FakeGateway(
      vendor: const DeviceVendor(
        manufacturer: 'samsung',
        brand: 'samsung',
        sdkInt: 34,
      ),
    );
    expect(await _service(gateway).shouldShowXiaomiGuide(), isFalse);
  });

  test('فتح الإعدادات بيمشي على المسار الصح لكل إذن', () async {
    final gateway = _FakeGateway();
    final service = _service(gateway);

    await service.openSettings();
    expect(gateway.appSettingsCalls, 1);

    await service.openSettings(notifications: true);
    expect(gateway.notificationSettingsCalls, 1);
    expect(gateway.appSettingsCalls, 1);
  });

  test('طلب استثناء البطارية بيتنفذ مرة واحدة وبيتسجل', () async {
    final gateway = _FakeGateway();
    final service = _service(gateway);

    expect(await service.isIgnoringBatteryOptimizations(), isFalse);
    await service.requestIgnoreBatteryOptimizations();
    expect(gateway.batteryRequests, 1);
    expect(await service.isIgnoringBatteryOptimizations(), isTrue);
  });
}
