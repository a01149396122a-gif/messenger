import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/features/settings/app_lock_settings_screen.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/palette_store.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/features/settings/chats_settings_screen.dart';
import 'package:messenger/features/settings/data_storage_screen.dart';
import 'package:messenger/features/settings/help_screen.dart';
import 'package:messenger/features/settings/media_settings_screens.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/settings/settings_widgets.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// تدقيق وظيفي لشاشات الإعدادات: كل صف بيفتح شاشته، وكل تحكم بيغيّر
/// الإعداد فعلًا وبيتحفظ. أي تست هنا بيفشل معناه تحكم وهمي أو بيعلق.
const AppUser _me = AppUser(
  id: 'me',
  username: 'example',
  displayName: 'نور حسن',
  onboarded: true,
);

FakeRepository _repository() {
  final repo = FakeRepository(me: _me);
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

Future<void> _loadFonts() async {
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
}

Future<void> _pump(WidgetTester tester, Widget screen,
    {double height = 844}) async {
  tester.view.physicalSize = Size(390, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (context, widget) => Directionality(
      textDirection: TextDirection.rtl,
      child: widget ?? const SizedBox.shrink(),
    ),
    home: screen,
  ));
  await tester.pumpAndSettle();
}

Widget _main() => SettingsScreen(
      repository: _repository(),
      auth: AuthService(),
      me: _me,
      onSignOut: () async {},
    );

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
    AppSettings.instance.textScale.value = 1.0;
    AppSettings.instance.imageOriginalQuality.value = false;
    AppSettings.instance.notificationSound.value = true;
    ThemeModeService.instance.mode.value = ThemeMode.dark;
  });

  testWidgets('كل صف في الشاشة الرئيسية بيفتح شاشته الحقيقية', (tester) async {
    // شاشة عالية عشان كل الصفوف تتبني في القايمة (ListView بيتحمل بالجزء الظاهر).
    await _pump(tester, _main(), height: 2400);

    Future<void> openRow(String title, Type screen) async {
      await tester.ensureVisible(find.text(title));
      await tester.pumpAndSettle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsOneWidget,
          reason: 'صف «$title» لازم يفتح $screen');
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    }

    await openRow('الخصوصية', PrivacySettingsScreen);
    await openRow('الإشعارات', NotificationsSettingsScreen);
    await openRow('البيانات والتخزين', DataStorageScreen);
    await openRow('المظهر', AppearanceScreen);
    await openRow('المحادثات', ChatsSettingsScreen);
    await openRow('قفل التطبيق', AppLockSettingsScreen);
  });

  testWidgets('شرح صف المظهر بيقول الوضع الحالي مش نص ثابت', (tester) async {
    ThemeModeService.instance.mode.value = ThemeMode.system;
    // الشاشة بقت أطول من ٨٤٤، وListView بيبني الظاهر بس — لازم تمرير
    // لصف «المظهر» قبل ما نتوقع شرحه.
    await _pump(tester, _main());
    await tester.scrollUntilVisible(find.text('المظهر'), 200);
    await tester.pumpAndSettle();
    expect(find.text('حسب النظام'), findsOneWidget,
        reason: 'شرح صف المظهر لازم يعكس الوضع المختار');
  });

  testWidgets('سويتش النغمة بيغيّر الإعداد وبيتحفظ', (tester) async {
    await _pump(tester, const NotificationsSettingsScreen());
    expect(AppSettings.instance.notificationSound.value, isTrue);
    await tester.tap(find.text('النغمة'));
    await tester.pumpAndSettle();
    expect(AppSettings.instance.notificationSound.value, isFalse,
        reason: 'الضغط على السويتش لازم يقلب القيمة');
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getBool('notif_sound_v1'), isFalse,
        reason: 'القيمة لازم تتحفظ في التخزين مش في الذاكرة بس');
  });

  testWidgets('سويتش الجودة الأصلية للصور بيغيّر الإعداد وبيتحفظ',
      (tester) async {
    await _pump(tester, const MediaUploadQualityScreen(), height: 2000);
    await tester.ensureVisible(find.text('الصور'));
    await tester.pumpAndSettle();
    expect(AppSettings.instance.imageOriginalQuality.value, isFalse);
    await tester.tap(find.text('الصور'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أفضل جودة'));
    await tester.pumpAndSettle();
    expect(AppSettings.instance.imageOriginalQuality.value, isTrue,
        reason: 'اختيار «أفضل جودة» لازم يقلب الإعداد');
  });

  testWidgets('اختيار حجم الخط بيتغيّر وبيتحفظ', (tester) async {
    await _pump(tester, const ChatFontSizeScreen(), height: 2000);
    await tester.ensureVisible(find.text('كبير'));
    await tester.pumpAndSettle();
    final before = AppSettings.instance.textScale.value;
    await tester.tap(find.text('كبير'));
    await tester.pumpAndSettle();
    expect(AppSettings.instance.textScale.value, greaterThan(before),
        reason: 'اختيار «كبير» لازم يرفع مقياس النص');
  });

  testWidgets('اختيار «مين يشوف آخر ظهور» بيتحفظ في السيرفر', (tester) async {
    final repo = _repository();
    await _pump(tester, PrivacySettingsScreen(repository: repo));
    await tester.tap(find.text('آخر ظهور'));
    await tester.pumpAndSettle();
    expect(find.text('مين يشوف آخر ظهورك؟'), findsOneWidget,
        reason: 'الصف لازم يفتح شيت الاختيار');
    await tester.tap(find.text('محدش').last);
    await tester.pumpAndSettle();
    expect(repo.privacy.lastSeen, PrivacyScope.nobody,
        reason: 'الاختيار لازم يوصل للسيرفر مش يفضل في الشاشة');
  });

  testWidgets('سويتش علامات القراءة بيتحفظ في السيرفر', (tester) async {
    final repo = _repository();
    await _pump(tester, PrivacySettingsScreen(repository: repo));
    expect(repo.privacy.readReceipts, isFalse);
    await tester.tap(find.text('علامات القراءة'));
    await tester.pumpAndSettle();
    expect(repo.privacy.readReceipts, isTrue,
        reason: 'السويتش لازم يحفظ في السيرفر');
  });

  testWidgets('نتيجة البحث بتفتح الشاشة الصح', (tester) async {
    await _pump(tester, _main());
    await tester.tap(find.byTooltip('بحث في الإعدادات'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'الخصوصية');
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(SettingsTile), matching: find.text('الخصوصية')));
    await tester.pumpAndSettle();
    expect(find.byType(PrivacySettingsScreen), findsOneWidget,
        reason: 'الدوس على نتيجة البحث لازم يوصل للشاشة نفسها');
  });

  testWidgets('قفل التطبيق: الضغط بيفتح خطوة تأكيد مش بيقفل من غير رقم',
      (tester) async {
    await _pump(tester, const AppLockSettingsScreen());
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    // يا بيطلب رقم سري (حوار)، يا بيفتح شاشة الضبط — بس ما يقفلش صامت.
    expect(find.text('رقم سري جديد'), findsOneWidget,
        reason: 'تفعيل القفل لازم يطلب رقم سري جديد قبل ما يقفل');
  });

  testWidgets('صفوف شاشة الحساب بتفتح محرّراتها', (tester) async {
    await _pump(
        tester,
        AccountSettingsScreen(
          repository: _repository(),
          auth: AuthService(),
          me: _me,
          initialName: _me.displayName,
        ),
        height: 1600);
    await tester.tap(find.text('الاسم'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField).evaluate(), isNotEmpty,
        reason: 'صف الاسم لازم يفتح محرّر مش يبقى صف ساكت');
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('النبذة'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField).evaluate(), isNotEmpty,
        reason: 'صف النبذة لازم يفتح محرّر');
  });

  testWidgets('شيت التحميل التلقائي بيفتح وفيه خيارات الشبكات', (tester) async {
    await _pump(tester, MediaAutoDownloadScreen(repository: _repository()),
        height: 2000);
    await tester.tap(find.text('الصور والملصقات').first);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet).evaluate(), isNotEmpty,
        reason: 'الصف لازم يفتح شيت التحميل التلقائي');
    expect(find.text('واي فاي'), findsWidgets,
        reason: 'الشيت فيه خيارات الشبكات');
  });

  testWidgets('صف المحظورين بيفتح شاشته', (tester) async {
    await _pump(tester, PrivacySettingsScreen(repository: _repository()),
        height: 1600);
    await tester.tap(find.text('المحظورون'));
    await tester.pumpAndSettle();
    expect(find.byType(BlockedUsersScreen), findsOneWidget);
  });

  testWidgets('اختيار باليت في المظهر بيغيّر الباليت النشط', (tester) async {
    PaletteStore.current.value = AppPalette.waDark;
    await _pump(tester, const AppearanceScreen(), height: 1400);
    final other = AppPalette.presets.firstWhere(
        (AppPalette p) => p.name != PaletteStore.current.value.name);
    await tester.tap(find.text(paletteLabels[other.name]!));
    await tester.pumpAndSettle();
    expect(PaletteStore.current.value.name, other.name,
        reason: 'اختيار الباليت لازم يغيّر الباليت النشط فعلًا');
  });

  testWidgets('فترة السماح في قفل التطبيق بتتحفظ', (tester) async {
    await _pump(tester, const AppLockSettingsScreen(), height: 1600);
    final before = AppLockService.instance.grace.value;
    final target =
        AppLockService.graceOptions.firstWhere((Duration d) => d != before);
    await tester.tap(find.text(AppLockService.graceLabel(target)));
    await tester.pumpAndSettle();
    expect(AppLockService.instance.grace.value, target,
        reason: 'اختيار فترة السماح لازم يتحفظ في الخدمة');
  });

  testWidgets('تقليل الحركة بيغيّر إعداد الحركة فعلًا', (tester) async {
    await _pump(tester, const AppearanceScreen(), height: 1400);
    final before = activeDesign.value.motionEnabled;
    await tester.tap(find.text('تقليل الحركة'));
    await tester.pumpAndSettle();
    expect(activeDesign.value.motionEnabled, !before,
        reason: 'السويتش لازم يقلب إعداد الحركة');
  });

  testWidgets('زرار معاينة المحادثة بيفتح شيت', (tester) async {
    await _pump(tester, ChatThemeDefaultsScreen(repository: _repository()),
        height: 2400);
    final preview = find.text('معاينة');
    expect(preview, findsWidgets);
    await tester.ensureVisible(preview.first);
    await tester.pumpAndSettle();
    await tester.tap(preview.first);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet).evaluate(), isNotEmpty,
        reason: 'المعاينة لازم تفتح شيت مش تبقى زرار ميت');
  });

  testWidgets('اختيار خلفية محادثة بيتحفظ في التخزين', (tester) async {
    await _pump(tester, ChatThemeDefaultsScreen(repository: _repository()),
        height: 2400);
    final swatches = find.descendant(
        of: find.byType(Wrap).first, matching: find.byType(InkWell));
    expect(swatches.evaluate().length, greaterThan(1),
        reason: 'شبكة الخلفيات لازم يكون فيها سواتشات قابلة للضغط');
    await tester.tap(swatches.at(1));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(
        prefs
            .getKeys()
            .any((String k) => k.startsWith('wallpaper_default_v1_')),
        isTrue,
        reason: 'اختيار الخلفية لازم يتحفظ مش يفضل في الذاكرة');
  });

  testWidgets('سويتش البصمة مقفول بقصد لما القفل نفسه مقفول', (tester) async {
    await _pump(tester, const AppLockSettingsScreen(), height: 1600);
    final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
    expect(switches.length, greaterThan(1));
    expect(switches[1].onChanged, isNull,
        reason: 'البصمة بتشتغل بعد تفعيل القفل بس');
  });

}
