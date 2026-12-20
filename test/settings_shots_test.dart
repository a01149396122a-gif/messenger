import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/models/app_user.dart';
import 'package:messenger/data/models/privacy_settings.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/features/settings/chats_settings_screen.dart';
import 'package:messenger/features/settings/data_storage_screen.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/features/profile/delete_account_screen.dart';
import 'package:messenger/features/settings/privacy_contacts_screen.dart';

import 'fake_repository.dart';

/// لقطات شاشة حقيقية لكل شاشات الإعدادات والخصوصية: الشاشة بتترسم في
/// اختبار ويجت على مقاس 390×844 (نفس مقاس تليفون المستخدم)، والصور
/// بتتحفظ في test/shots.
///
/// بيتشغل بـ: flutter test test/settings_shots_test.dart --update-goldens
const _previewFamily = 'Settings preview Arabic';
final _previewFont = Platform.environment['SETTINGS_PREVIEW_FONT'];
String? get _skipGolden => _previewFont == null
    ? 'Set SETTINGS_PREVIEW_FONT to the reference Arabic font.'
    : null;

Future<void> _loadAppFonts() async {
  final previewFont = _previewFont;
  if (previewFont == null) return;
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

  final loader = FontLoader(_previewFamily);
  final bytes = File(previewFont).readAsBytesSync();
  loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  await loader.load();
}

const AppUser _me = AppUser(
  id: 'me',
  username: 'example',
  displayName: 'نور حسن',
  onboarded: true,
);

FakeRepository _repository() {
  final repo = FakeRepository(me: _me)..blocked.add('friend');
  repo.abouts['me'] = 'بنبني حاجات صغيرة، وبصلّح حاجات أكبر.';
  repo.privacy = const PrivacySettings(
    lastSeen: PrivacyScope.contacts,
    profilePhoto: PrivacyScope.contacts,
    about: PrivacyScope.everyone,
    status: PrivacyScope.nobody,
    readReceipts: false,
    mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi, MediaNetwork.mobile},
  );
  repo.privacyContacts
      .add(const AppUser(id: 'sara', username: 'sara', displayName: 'سارة'));
  return repo;
}

Widget _wrap({required bool dark, required Widget child}) {
  final base = dark ? AppTheme.dark() : AppTheme.light();
  final text = base.textTheme.apply(fontFamily: _previewFamily);
  final theme = base.copyWith(
    textTheme: text,
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: _previewFamily),
    appBarTheme: base.appBarTheme.copyWith(titleTextStyle: text.titleLarge),
    dialogTheme: base.dialogTheme.copyWith(titleTextStyle: text.titleLarge),
    filledButtonTheme: FilledButtonThemeData(
        style: base.filledButtonTheme.style
            ?.copyWith(textStyle: WidgetStatePropertyAll(text.labelLarge))),
    textButtonTheme: TextButtonThemeData(
        style: base.textButtonTheme.style
            ?.copyWith(textStyle: WidgetStatePropertyAll(text.labelLarge))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: base.outlinedButtonTheme.style
            ?.copyWith(textStyle: WidgetStatePropertyAll(text.labelLarge))),
    listTileTheme: base.listTileTheme.copyWith(
        titleTextStyle: text.bodyLarge, subtitleTextStyle: text.bodySmall),
    extensions: <ThemeExtension<dynamic>>[
      dark ? AppTokens.dark : AppTokens.light,
    ],
  );
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    builder: (context, widget) => Directionality(
      textDirection: TextDirection.rtl,
      child: widget ?? const SizedBox.shrink(),
    ),
    home: KeyedSubtree(key: ValueKey(dark), child: child),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PackageInfo.setMockInitialValues(
        appName: 'رسايل',
        packageName: 'com.abdullah.messenger',
        version: '0.3.41',
        buildNumber: '61',
        buildSignature: '');
    AppSettings.instance.notificationSound.value = true;
    AppSettings.instance.notificationVibrate.value = true;
    AppSettings.instance.notificationPreview.value = true;
    AppSettings.instance.textScale.value = 1.0;
    ThemeModeService.instance.mode.value = ThemeMode.dark;
  });

  /// بيرسم شاشة واحدة في الوضعين ويحفظ اللقطتين.
  Future<void> shootBoth(
    WidgetTester tester,
    String name,
    Widget Function(FakeRepository repository) build, {
    Future<void> Function(WidgetTester tester)? afterPump,
  }) async {
    for (final dark in <bool>[true, false]) {
      ThemeModeService.instance.mode.value =
          dark ? ThemeMode.dark : ThemeMode.light;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final repo = _repository();
      AppSettings.instance.networkBytes.value = 256000;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_wrap(dark: dark, child: build(repo)));
      await tester.pumpAndSettle();
      if (afterPump != null) {
        await afterPump(tester);
        await tester.pumpAndSettle();
      }
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
            'shots/settings_${name}_${dark ? 'dark' : 'light'}.png'),
      );
    }
  }

  testWidgets('الإعدادات', skip: _skipGolden != null, (tester) async {
    await shootBoth(
      tester,
      'main',
      (repo) => SettingsScreen(
        repository: repo,
        auth: AuthService(),
        me: _me,
        onSignOut: () async {},
      ),
    );
  });

  testWidgets('الحساب', skip: _skipGolden != null, (tester) async {
    await shootBoth(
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

  testWidgets('الخصوصية', skip: _skipGolden != null, (tester) async {
    await shootBoth(
      tester,
      'privacy',
      (repo) => PrivacySettingsScreen(repository: repo),
    );
  });

  testWidgets('الخصوصية — اختيار مين يشوف', skip: _skipGolden != null,
      (tester) async {
    await shootBoth(
      tester,
      'privacy_scope',
      (repo) => PrivacySettingsScreen(repository: repo),
      afterPump: (tester) async {
        await tester.tap(find.text('آخر ظهور'));
        await tester.pumpAndSettle();
        expect(find.text('مين يشوف آخر ظهورك؟'), findsOneWidget);
      },
    );
  });

  testWidgets('الإشعارات', skip: _skipGolden != null, (tester) async {
    await shootBoth(
      tester,
      'notifications',
      (repo) => const NotificationsSettingsScreen(),
    );
  });

  testWidgets('البيانات والتخزين', skip: _skipGolden != null, (tester) async {
    await shootBoth(
      tester,
      'data',
      (repo) => DataStorageScreen(
        repository: repo,
      ),
    );
  });

  testWidgets('المظهر', skip: _skipGolden != null, (tester) async {
    await shootBoth(tester, 'appearance', (repo) => const AppearanceScreen());
  });

  testWidgets('المحادثات', skip: _skipGolden != null, (tester) async {
    await shootBoth(
      tester,
      'chats',
      (repo) => ChatsSettingsScreen(repository: repo),
    );
  });
  testWidgets('جهات اتصال الخصوصية', skip: _skipGolden != null, (tester) async {
    await shootBoth(
        tester, 'contacts', (repo) => PrivacyContactsScreen(repository: repo));
  });

  testWidgets('المحظورون', skip: _skipGolden != null, (tester) async {
    await shootBoth(
        tester, 'blocked', (repo) => BlockedUsersScreen(repository: repo));
  });

  testWidgets('حذف حسابي', skip: _skipGolden != null, (tester) async {
    await shootBoth(
        tester, 'delete', (_) => DeleteAccountScreen(auth: AuthService()));
  });

  testWidgets('اللغة', skip: _skipGolden != null, (tester) async {
    await shootBoth(
      tester,
      'language',
      (repo) => SettingsScreen(repository: repo, auth: AuthService(), me: _me),
      afterPump: (tester) async {
        await tester.ensureVisible(find.text('اللغة'));
        await tester.tap(find.text('اللغة'));
        await tester.pumpAndSettle();
        expect(find.text('اللغة الوحيدة المتاحة حاليًا'), findsOneWidget);
      },
    );
  });

  testWidgets('الخصوصية وعلامات القراءة شغالة', skip: _skipGolden != null,
      (tester) async {
    await shootBoth(tester, 'privacy_receipts_on', (repo) {
      repo.privacy = repo.privacy.copyWith(readReceipts: true);
      return PrivacySettingsScreen(repository: repo);
    });
  });
}
