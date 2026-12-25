import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/settings/app_lock_settings_screen.dart';
import 'package:messenger/features/settings/chats_settings_screen.dart';
import 'package:messenger/features/settings/data_storage_screen.dart';
import 'package:messenger/features/settings/help_screen.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/features/settings/privacy_contacts_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// حالات العرض لكل شاشات الإعدادات الفرعية: أضيق عرض (٣٢٠) وأكبر مقياس
/// نص (١.٣)، وحالة الفاضي في قوايم الخصوصية.
const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah_alqahtani_1998',
  displayName: 'عبدالله محمد أحمد عبد الرحمن الواحد',
  onboarded: true,
);

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT']!;
  final f = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (f.existsSync()) {
    final l = FontLoader('MaterialIcons');
    l.addFont(Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)));
    await l.load();
  }
}

Future<void> _pump(WidgetTester tester, Widget screen,
    {double width = 320, double scale = 1.3}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  AppSettings.instance.textScale.value = scale;
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (context, widget) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: widget ?? const SizedBox.shrink(),
      ),
    ),
    home: screen,
  ));
  await tester.pumpAndSettle();
}


/// خدمة أذونات بترد أبدًا: بتحاكي منصة مش مدعومة (القناة ما بتردش).
class _HangingService extends PermissionService {
  @override
  Future<PermissionState?> status(AppPermission permission) =>
      Completer<PermissionState?>().future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PackageInfo.setMockInitialValues(
        appName: 'رسايل',
        packageName: 'com.abdullah.messenger',
        version: '0.3.41',
        buildNumber: '61',
        buildSignature: '');
    ThemeModeService.instance.mode.value = ThemeMode.dark;
  });

  final screens = <String, Widget Function(FakeRepository)>{
    'الخصوصية': (r) => PrivacySettingsScreen(repository: r),
    'الإشعارات': (r) => const NotificationsSettingsScreen(),
    'البيانات والتخزين': (r) => DataStorageScreen(repository: r),
    'المحادثات': (r) => ChatsSettingsScreen(repository: r),
    'قفل التطبيق': (r) => const AppLockSettingsScreen(),
    'المساعدة': (r) => const HelpScreen(),
  };

  for (final entry in screens.entries) {
    testWidgets('${entry.key}: عرض ٣٢٠ ومقياس ١.٣ من غير overflow',
        (tester) async {
      await _pump(tester, entry.value(FakeRepository(me: _me)));
      expect(tester.takeException(), isNull,
          reason: '${entry.key} لازم تتحمل أضيق عرض وأكبر نص');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
    });
  }

  testWidgets('جهات اتصال الخصوصية: حالة فاضية بتشرح نفسها', (tester) async {
    final repo = FakeRepository(me: _me)..privacyContacts.clear();
    await _pump(tester, PrivacyContactsScreen(repository: repo),
        width: 390, scale: 1.0);
    expect(find.textContaining('مفيش'), findsWidgets,
        reason: 'القايمة الفاضية لازم تقول للمستخدم إنها فاضية');
  });

  testWidgets('شاشة المساعدة ما بتسيبش مؤقت شغال بعد ما تتقفل', (tester) async {
    await _pump(tester, HelpScreen(service: _HangingService()),
        width: 390, scale: 1.0);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
