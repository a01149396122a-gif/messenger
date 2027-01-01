import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/settings/settings_widgets.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// أرقام صف الإعدادات من الـAPK، مقاسة على الشاشة الحقيقية.
///
/// كل رقم مربوط بالـID والملف اللي جه منه (APK واتساب 2.26.49.1):
/// - عنوان الصف 16sp: ستايل `0x7f150401` → `textSize = @dimen 0x7f071381`.
/// - شرح الصف 14sp: ستايل `0x7f150400` → `textSize = @dimen 0x7f071387`،
///   و`lineSpacingExtra = 3dp` في `0x7f0e1544.xml`.
/// - حشو الصف 24 أفقي / 16 رأسي: `0x7f070f85` / `0x7f070f89`.
/// - الفاصل 0.5dp: ستايل `0x7f1503eb` (`layout_height=0.5dp`، ٨٦ layout).
/// - الأيقونة 24dp بلون النص الثانوي: `icons.md` + `app:0x7f040738="?0x7f0409c2"`.
///
/// بيتشغل بـ: flutter test test/settings_apk_metrics_test.dart
const AppUser _me = AppUser(
  id: 'me',
  username: 'example',
  displayName: 'نور حسن',
  onboarded: true,
);

FakeRepository _repository() {
  final repo = FakeRepository(me: _me);
  repo.abouts['me'] = 'بنبني حاجات صغيرة، وبصلّح حاجات أكبر.';
  repo.privacy = const PrivacySettings(
    lastSeen: PrivacyScope.contacts,
    profilePhoto: PrivacyScope.contacts,
    about: PrivacyScope.everyone,
    status: PrivacyScope.nobody,
    readReceipts: false,
    mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi, MediaNetwork.mobile},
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

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (context, widget) => Directionality(
      textDirection: TextDirection.rtl,
      child: widget ?? const SizedBox.shrink(),
    ),
    home: SettingsScreen(
      repository: _repository(),
      auth: AuthService(),
      me: _me,
      onSignOut: () async {},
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
    AppSettings.instance.textScale.value = 1.0;
    ThemeModeService.instance.mode.value = ThemeMode.dark;
  });

  testWidgets('عنوان الصف 16sp وشرحه 14sp + 3dp', (tester) async {
    await _pump(tester);
    final tile = find.byType(SettingsTile).first;
    final title = tester.widget<Text>(find.descendant(
      of: tile,
      matching: find.text('الحساب'),
    ));
    final subtitle = tester.widget<Text>(find.descendant(
      of: tile,
      matching: find.text('الاسم والنبذة'),
    ));

    expect(title.style?.fontSize, 16,
        reason: 'عنوان الصف: APK 16sp (0x7f150401 → 0x7f071381)');
    expect(subtitle.style?.fontSize, 14,
        reason: 'شرح الصف: APK 14sp (0x7f150400 → 0x7f071387)');
    // 14sp + 3dp lineSpacingExtra = سطر 17dp.
    final lineBox = subtitle.style!.fontSize! * subtitle.style!.height!;
    expect(lineBox, moreOrLessEquals(17, epsilon: 0.05),
        reason: 'سطر الشرح 17dp = 14sp + 3dp lineSpacingExtra');
  });

  testWidgets('حشو الصف 24 أفقي و16 رأسي', (tester) async {
    await _pump(tester);
    final tile = find.byType(SettingsTile).first;
    final listTile = tester.widget<ListTile>(find.descendant(
      of: tile,
      matching: find.byType(ListTile),
    ));
    final padding = listTile.contentPadding as EdgeInsetsDirectional;
    expect(padding.start, 24,
        reason: 'حشو الصف الأفقي: APK 24dp (0x7f070f85)');
    expect(padding.end, 24,
        reason: 'حشو الصف الأفقي: APK 24dp (0x7f070f85)');
    expect(listTile.minVerticalPadding, 16,
        reason: 'حشو الصف الرأسي: APK 16dp (0x7f070f89)');
  });

  testWidgets('الفاصل 0.5dp', (tester) async {
    await _pump(tester);
    final dividers = find.descendant(
      of: find.byType(SettingsCard),
      matching: find.byType(Divider),
    );
    expect(dividers, findsWidgets);
    final box = tester.renderObject<RenderBox>(dividers.first);
    expect(box.size.height, moreOrLessEquals(0.5, epsilon: 0.001),
        reason: 'الفاصل: APK 0.5dp (ستايل 0x7f1503eb) — عندنا ${box.size.height}');
  });

  testWidgets('أيقونة الصف 24dp بلون النص الثانوي', (tester) async {
    await _pump(tester);
    final tile = find.byType(SettingsTile).first;
    final icon = tester.widget<Icon>(find.descendant(
      of: tile,
      matching: find.byType(Icon),
    ).first);
    expect(icon.size, 24,
        reason: 'أيقونة الصف: APK 24dp (أغلب أيقونات settings في icons.md)');
    final colors = AppTheme.dark().extension<AppColors>()!;
    expect(icon.color, colors.textSecondary,
        reason: 'لون الأيقونة: نفس لون الشرح (app:0x7f040738="?0x7f0409c2")');
  });
}
