import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/profile_card.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// حالات شاشة الحساب: فشل تحميل النبذة، اسم طويل، عرض ٣٢٠، ومقياس ١.٣.
const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah_alqahtani_1998',
  displayName: 'عبدالله محمد أحمد عبد الرحمن الواحد',
  onboarded: true,
);

/// مستودع بيفشل في قراءة بطاقة البروفايل (حالة «مفيش شبكة»).
class _FailingRepository extends FakeRepository {
  _FailingRepository({required super.me});

  @override
  Future<ProfileCard?> profileCard(String uid) async {
    calls.add('profileCard:$uid');
    throw const SocketException('no network');
  }
}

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

Future<void> _pump(WidgetTester tester, FakeRepository repo,
    {double width = 390, double scale = 1.0}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  AppSettings.instance.textScale.value = scale;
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
    home: AccountSettingsScreen(
      repository: repo,
      auth: AuthService(),
      me: _me,
      initialName: _me.displayName,
    ),
  ));
  await tester.pumpAndSettle();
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

  testWidgets('فشل تحميل النبذة بيقول للمستخدم يعيد المحاولة',
      (tester) async {
    final repo = _FailingRepository(me: _me);
    await _pump(tester, repo);
    expect(find.text('النبذة محمّلتش. اضغط وحاول تاني.'), findsOneWidget,
        reason: 'الحالة الفاشلة لازم تشرح نفسها بدل ما تسيب الصف ساكت');
    await tester.tap(find.text('النبذة'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.startsWith('profileCard')).length,
        greaterThan(1),
        reason: 'الضغط في حالة الفشل لازم يعيد المحاولة');
  });

  testWidgets('اسم ويوزرنيم طويلين على عرض ٣٢٠ من غير overflow',
      (tester) async {
    await _pump(tester, FakeRepository(me: _me), width: 320);
    expect(tester.takeException(), isNull,
        reason: 'مفيش overflow على أضيق عرض');
    expect(find.text(_me.displayName), findsWidgets);
  });

  testWidgets('مقياس نص ١.٣ على ٣٢٠ من غير overflow', (tester) async {
    await _pump(tester, FakeRepository(me: _me), width: 320, scale: 1.3);
    expect(tester.takeException(), isNull,
        reason: 'مفيش overflow مع تكبير النص');
  });
}
