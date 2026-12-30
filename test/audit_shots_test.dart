@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/features/profile/delete_account_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'shot_precache.dart';

/// لقطات «قبل/بعد» لبنود التدقيق: نفس الملف بيتشغّل على الفرع القديم
/// وعلى الفرع المعدّل، فالمقارنة بينهم عادلة.
Future<void> _loadAppFonts() async {
  const weights = <String>[
    'assets/fonts/IBMPlexSansArabic-400.ttf',
    'assets/fonts/IBMPlexSansArabic-500.ttf',
    'assets/fonts/IBMPlexSansArabic-600.ttf',
    'assets/fonts/IBMPlexSansArabic-700.ttf',
  ];
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final iconFile = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (iconFile.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons');
    iconLoader.addFont(Future<ByteData>.value(
      ByteData.view(iconFile.readAsBytesSync().buffer),
    ));
    await iconLoader.load();
  }
  final loader = FontLoader('IBMPlexSansArabic');
  for (final path in weights) {
    // الخطوط اتشالت من الريبو (التطبيق بياخد خط النظام)، فلو الملف مش
    // موجود بنكمّل بخط الاختبار الافتراضي بدل ما الاختبار يقع.
    final file = File(path);
    if (!file.existsSync()) continue;
    loader.addFont(Future<ByteData>.value(
      ByteData.view(file.readAsBytesSync().buffer),
    ));
  }
  await loader.load();
}

const AppUser _me = AppUser(
  id: 'me',
  username: 'example',
  displayName: 'نور حسن',
  onboarded: true,
);

const String _longBio =
    'مهندس برمجيات في القاهرة، بحب أبني حاجات صغيرة بتفيد ناس كتير، وبقرأ في وقت الفراغ عن التاريخ والأدب.';

FakeRepository _repository() {
  final repo = FakeRepository(me: _me)..blocked.add('friend');
  repo.abouts['me'] = _longBio;
  repo.privacy = const PrivacySettings(
    lastSeen: PrivacyScope.contacts,
    profilePhoto: PrivacyScope.contacts,
    about: PrivacyScope.everyone,
    status: PrivacyScope.nobody,
    readReceipts: false,
    mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi},
  );
  return repo;
}

Widget _wrap(Widget child) {
  final theme = AppTheme.dark();
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    builder: (context, widget) => Directionality(
      textDirection: TextDirection.rtl,
      child: widget ?? const SizedBox.shrink(),
    ),
    home: child,
  );
}

Future<void> _shoot(
  WidgetTester tester,
  String name,
  Widget Function(FakeRepository repo) build, {
  Size size = const Size(390, 844),
  Future<void> Function(WidgetTester tester)? afterPump,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = _repository();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(_wrap(build(repo)));
  await tester.pumpAndSettle();
  // اللوجو صورة أصول: من غير التحميل المسبق ده اللقطة بتطلع من غيره
  // على حسب توقيت التشغيل (كان بيعدّي محليًا ويفشل على CI).
  await precacheShotImages(tester);
  if (afterPump != null) await afterPump(tester);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('audit/$name.png'),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('profile', (tester) async {
    await _shoot(tester, 'profile',
        (repo) => ProfileScreen(repository: repo, auth: AuthService(), me: _me));
  });

  testWidgets('profile_username_dialog', (tester) async {
    await _shoot(
      tester,
      'profile_username_dialog',
      (repo) => ProfileScreen(repository: repo, auth: AuthService(), me: _me),
      afterPump: (tester) async {
        final row = find.text('اسم المستخدم');
        if (row.evaluate().isNotEmpty) {
          await tester.tap(row.first);
          await tester.pumpAndSettle();
        }
      },
    );
  });

  testWidgets('account', (tester) async {
    await _shoot(
      tester,
      'account',
      (repo) => AccountSettingsScreen(
        repository: repo,
        auth: AuthService(),
        me: _me,
        initialName: _me.displayName,
      ),
    );
  });

  testWidgets('account_name_dialog', (tester) async {
    await _shoot(
      tester,
      'account_name_dialog',
      (repo) => AccountSettingsScreen(
        repository: repo,
        auth: AuthService(),
        me: _me,
        initialName: _me.displayName,
      ),
      afterPump: (tester) async {
        await tester.tap(find.text('الاسم'));
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('settings', (tester) async {
    await _shoot(
        tester,
        'settings',
        (repo) =>
            SettingsScreen(repository: repo, auth: AuthService(), me: _me));
  });

  testWidgets('blocked', (tester) async {
    await _shoot(
        tester, 'blocked', (repo) => BlockedUsersScreen(repository: repo));
  });

  testWidgets('delete', (tester) async {
    await _shoot(tester, 'delete', (_) => DeleteAccountScreen(auth: AuthService()));
  });

  testWidgets('settings_desktop', (tester) async {
    await _shoot(
      tester,
      'settings_desktop',
      (repo) =>
          SettingsScreen(repository: repo, auth: AuthService(), me: _me),
      size: const Size(1280, 800),
    );
  });

  testWidgets('settings_320', (tester) async {
    await _shoot(
      tester,
      'settings_320',
      (repo) =>
          SettingsScreen(repository: repo, auth: AuthService(), me: _me),
      size: const Size(320, 640),
    );
  });

  testWidgets('settings_320_long_names', (tester) async {
    const longUser = AppUser(
      id: 'me',
      username: 'abdullah_khaled_design',
      displayName: 'عبدالله خالد محمد السيد',
      onboarded: true,
    );
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = _repository()
      ..savedDisplayName = 'عبدالله خالد محمد السيد إبراهيم'
      ..abouts['me'] = '$_longBio $_longBio';
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_wrap(
        SettingsScreen(repository: repo, auth: AuthService(), me: longUser)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('audit/settings_320_long_names.png'));
  });

  testWidgets('settings_820_tablet', (tester) async {
    await _shoot(
      tester,
      'settings_820_tablet',
      (repo) =>
          SettingsScreen(repository: repo, auth: AuthService(), me: _me),
      size: const Size(820, 1180),
    );
  });

  testWidgets('account_320', (tester) async {
    await _shoot(
      tester,
      'account_320',
      (repo) => AccountSettingsScreen(
        repository: repo,
        auth: AuthService(),
        me: _me,
        initialName: _me.displayName,
      ),
      size: const Size(320, 640),
    );
  });

  testWidgets('account_desktop', (tester) async {
    await _shoot(
      tester,
      'account_desktop',
      (repo) => AccountSettingsScreen(
        repository: repo,
        auth: AuthService(),
        me: _me,
        initialName: _me.displayName,
      ),
      size: const Size(1280, 800),
    );
  });
}
