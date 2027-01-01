import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/linked_device.dart';
import 'package:messenger/features/settings/linked_devices_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

List<LinkedDevice> _devices() => <LinkedDevice>[
      LinkedDevice(
        deviceId: 'dev-this-phone',
        name: 'جهاز Android',
        platform: 'android',
        lastActiveAt: DateTime.now().subtract(const Duration(minutes: 1)),
      ),
      LinkedDevice(
        deviceId: 'dev-old-tablet',
        name: 'تابلت',
        platform: 'android',
        lastActiveAt: DateTime.now().subtract(const Duration(hours: 5)),
      ),
      LinkedDevice(
        deviceId: 'dev-web',
        name: '',
        platform: 'web',
        lastActiveAt: DateTime.now().subtract(const Duration(days: 9)),
      ),
    ];

Future<void> _pump(WidgetTester tester, Widget home) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Cairo'),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: home,
  ));
  await tester.pumpAndSettle();
}

Future<void> _shot(WidgetTester tester, String name) => expectLater(
    find.byType(MaterialApp), matchesGoldenFile('shots/qa/$name.png'));

void main() {
  testWidgets('shot: الأجهزة المرتبطة', (WidgetTester tester) async {
    await _pump(
      tester,
      LinkedDevicesScreen(
        repository: FakeRepository()..devices = _devices(),
        currentDeviceId: () async => 'dev-this-phone',
        signOutOthers: () async {},
      ),
    );
    await _shot(tester, 'linked_devices');
  });

  testWidgets('shot: صف الأجهزة في الإعدادات', (WidgetTester tester) async {
    await _pump(
      tester,
      SettingsScreen(
        repository: FakeRepository()..devices = _devices(),
        auth: AuthService(),
        me: _me,
      ),
    );
    await _shot(tester, 'settings_devices_row');
  });
}
