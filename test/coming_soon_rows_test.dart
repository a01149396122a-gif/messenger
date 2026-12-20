import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/data/permission_service.dart';

import 'fake_repository.dart';

class _DeniedNotifications extends PermissionGateway {
  int opened = 0;

  @override
  Future<PermissionState> status(AppPermission permission) async =>
      permission == AppPermission.notifications
          ? PermissionState.denied
          : PermissionState.granted;

  @override
  Future<PermissionState> request(AppPermission permission) async =>
      PermissionState.denied;

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> openNotificationSettings() async => opened++;

  @override
  Future<bool> openAutostartSettings() async => false;

  @override
  Future<DeviceVendor> deviceVendor() async => DeviceVendor.unknown;

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => true;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Widget app(Widget child) =>
      MaterialApp(theme: AppTheme.dark(), home: child);

  testWidgets('صفوف «قريبًا» موجودة ومش قابلة للضغط', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(app(SettingsScreen(
        repository: repo, auth: AuthService(), me: repo.me)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('الأجهزة المرتبطة'), 200);
    expect(find.text('قريبًا'), findsWidgets);
    await tester.tap(find.text('الأجهزة المرتبطة'));
    await tester.pumpAndSettle();
    expect(find.text('الأجهزة المرتبطة'), findsOneWidget);
  });

  testWidgets('الخصوصية فيها المجموعات والرسايل المؤقتة كقريبًا',
      (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(app(PrivacySettingsScreen(repository: repo)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('الرسايل المؤقتة'), 200);
    expect(find.text('المجموعات'), findsOneWidget);
    expect(find.text('الرسايل المؤقتة'), findsOneWidget);
    expect(find.text('قريبًا'), findsWidgets);
  });

  testWidgets('الإشعارات المقفولة بتظهر كتنبيه فيه طريق للإعدادات',
      (tester) async {
    final gateway = _DeniedNotifications();
    final repo = FakeRepository();
    await tester.pumpWidget(app(SettingsScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      permissionService: PermissionService(
        gateway: gateway,
        preferences: () async => SharedPreferences.getInstance(),
      ),
    )));
    await tester.pumpAndSettle();
    expect(find.text('الإشعارات مقفولة'), findsOneWidget);
    await tester.tap(find.text('افتح إعدادات الإشعارات'));
    await tester.pumpAndSettle();
    expect(gateway.opened, 1);
  });
}
