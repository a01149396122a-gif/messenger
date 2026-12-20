import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/permissions/permissions_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubGateway implements PermissionGateway {
  _StubGateway(this.states, {this.vendor = DeviceVendor.unknown});

  final Map<AppPermission, PermissionState> states;
  final DeviceVendor vendor;
  int settingsCalls = 0;

  @override
  Future<PermissionState> status(AppPermission permission) async =>
      states[permission] ?? PermissionState.denied;

  @override
  Future<PermissionState> request(AppPermission permission) async =>
      states[permission] ?? PermissionState.denied;

  @override
  Future<void> openAppSettings() async {
    settingsCalls++;
  }

  @override
  Future<void> openNotificationSettings() async {
    settingsCalls++;
  }

  @override
  Future<bool> openAutostartSettings() async => true;

  @override
  Future<DeviceVendor> deviceVendor() async => vendor;

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => false;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('شاشة الأذونات بتعرض حالة كل إذن', (tester) async {
    final gateway = _StubGateway(<AppPermission, PermissionState>{
      AppPermission.notifications: PermissionState.granted,
      AppPermission.microphone: PermissionState.denied,
      AppPermission.photos: PermissionState.permanentlyDenied,
    });

    await tester.pumpWidget(
      MaterialApp(
        home: PermissionsScreen(
          service: PermissionService(gateway: gateway),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('الإشعارات'), findsOneWidget);
    expect(find.text('الميكروفون'), findsOneWidget);
    expect(find.text('الصور'), findsOneWidget);
    expect(find.text('مفتوح'), findsOneWidget);
    expect(find.text('مقفول — ينفع تطلبه تاني'), findsOneWidget);
    expect(find.text('مقفول نهائيًا — من إعدادات النظام'), findsOneWidget);
  });

  testWidgets('مستخدم شاومي بيشوف مدخل إعدادات شاومي', (tester) async {
    final gateway = _StubGateway(
      <AppPermission, PermissionState>{
        AppPermission.notifications: PermissionState.granted,
      },
      vendor: const DeviceVendor(
        manufacturer: 'Xiaomi',
        brand: 'Redmi',
        sdkInt: 34,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PermissionsScreen(
          service: PermissionService(gateway: gateway),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('إعدادات شاومي'), findsOneWidget);
  });

  testWidgets('جهاز مش شاومي مبيشوفش مدخل شاومي', (tester) async {
    final gateway = _StubGateway(<AppPermission, PermissionState>{
      AppPermission.notifications: PermissionState.granted,
    });

    await tester.pumpWidget(
      MaterialApp(
        home: PermissionsScreen(
          service: PermissionService(gateway: gateway),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('إعدادات شاومي'), findsNothing);
  });
}
