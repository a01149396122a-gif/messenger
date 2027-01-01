@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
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
import 'shot_precache.dart';

/// لقطات شاشة حقيقية لكل شاشات الإعدادات والخصوصية: الشاشة بتترسم في
/// اختبار ويجت على مقاس 390×844 (نفس مقاس تليفون المستخدم)، والصور
/// بتتحفظ في test/shots.
///
/// بيتشغل بـ: flutter test test/settings_shots_test.dart --update-goldens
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
  var loaded = 0;
  for (final path in weights) {
    // الخطوط اتشالت من الريبو (التطبيق بياخد خط النظام)، فلو الملف مش
    // موجود بنكمّل بخط الاختبار الافتراضي بدل ما الاختبار يقع.
    final file = File(path);
    if (!file.existsSync()) continue;
    loader.addFont(
        Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)));
    loaded++;
  }
  if (loaded > 0) await loader.load();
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
  final theme = dark ? AppTheme.dark() : AppTheme.light();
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
        appName: 'Kokly',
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
      // اللوجو في تذييل شاشات الإعدادات: من غير تحميله قبل اللقطة بيطلع
      // الجولدن من غيره ويفشل على CI.
      await precacheShotImages(tester);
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

  testWidgets('الإعدادات', (tester) async {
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

  testWidgets('الحساب', (tester) async {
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

  testWidgets('الخصوصية', (tester) async {
    await shootBoth(
      tester,
      'privacy',
      (repo) => PrivacySettingsScreen(repository: repo),
    );
  });

  testWidgets('الخصوصية — اختيار مين يشوف', (tester) async {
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

  testWidgets('الإشعارات', (tester) async {
    await shootBoth(
      tester,
      'notifications',
      (repo) => const NotificationsSettingsScreen(),
    );
  });

  testWidgets('البيانات والتخزين', (tester) async {
    await shootBoth(
      tester,
      'data',
      (repo) => DataStorageScreen(
        repository: repo,
      ),
    );
  });

  testWidgets('المظهر', (tester) async {
    await shootBoth(tester, 'appearance', (repo) => const AppearanceScreen());
  });

  testWidgets('المحادثات', (tester) async {
    await shootBoth(
      tester,
      'chats',
      (repo) => ChatsSettingsScreen(repository: repo),
    );
  });
  testWidgets('جهات اتصال الخصوصية', (tester) async {
    await shootBoth(
        tester, 'contacts', (repo) => PrivacyContactsScreen(repository: repo));
  });

  testWidgets('المحظورون', (tester) async {
    await shootBoth(
        tester, 'blocked', (repo) => BlockedUsersScreen(repository: repo));
  });

  testWidgets('حذف حسابي', (tester) async {
    await shootBoth(
        tester, 'delete', (_) => DeleteAccountScreen(auth: AuthService()));
  });
  testWidgets('آخر الإعدادات بعد التمرير', (tester) async {
    await shootBoth(
        tester,
        'bottom',
        (repo) =>
            SettingsScreen(repository: repo, auth: AuthService(), me: _me),
        afterPump: (tester) async {
      // الشاشة بقت أطول (٤ مجموعات + فوتر الإصدار)، فبنمرّر لحد الصف
      // بدل ensureVisible اللي كان بيسيبه على حرف الشاشة.
      // تمرير صريح على الـScrollable بتاع الشاشة: `scrollUntilVisible`
      // من غير `scrollable` بيدوّر على أول Scrollable في الشجرة، ولو مالقاش
      // بيرمي «Bad state: No element».
      // القايمة كسولة: آخر الأقسام مش في الشجرة غير لما تقرب من الشاشة،
      // فـ`ensureVisible` لوحده بيرمي «Bad state: No element». بنسحب حلقة
      // قصيرة لحد ما القسم يتبني، وبعدها بنثبّته في العرض.
      // **صف «اللغة» اتشال من الإعدادات** (كان الصف الوحيد اللي مالوش
      // إجراء، والتطبيق عربي بس — شوف settings_screen.dart:863). الهدف
      // بقى آخر قسم فعلي في الشاشة، عشان اللقطة تفضل بتصوّر «الإعدادات
      // بعد التمرير» زي ما كانت.
      const String target = 'المساعدة';
      for (var i = 0;
          i < 12 && find.text(target).evaluate().isEmpty;
          i++) {
        final Finder scrollable = find.byType(Scrollable);
        if (scrollable.evaluate().isEmpty) break;
        await tester.drag(scrollable.first, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      expect(find.text(target), findsWidgets,
          reason: 'آخر قسم في الإعدادات مالوش طريق للوصول بالسحب');
      await tester.ensureVisible(find.text(target));
      await tester.pumpAndSettle();
      // **صف «اللغة» اتشال بقرار** (كان الصف الوحيد اللي مالوش إجراء —
      // شوف settings_screen.dart:863). التست بيثبت إنه مش راجع بالغلط،
      // وإن قسم المساعدة اللي تحت بيوصل له بالسحب.
      expect(find.text('اللغة'), findsNothing,
          reason: 'صف اللغة اتشال من الإعدادات — لو رجع، ده تغيير لازم يبان');
      expect(find.text('المساعدة'), findsWidgets);
    });
  });

  testWidgets('الخصوصية وعلامات القراءة شغالة', (tester) async {
    await shootBoth(tester, 'privacy_receipts_on', (repo) {
      repo.privacy = repo.privacy.copyWith(readReceipts: true);
      return PrivacySettingsScreen(repository: repo);
    });
  });
}
