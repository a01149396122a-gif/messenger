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

/// البحث في الإعدادات: بيظهر من الهيدر، بيفلتر الصفوف، بيقول «مفيش نتايج»،
/// وبيرجّع القايمة كاملة لما يتقفل.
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

/// صف في الإعدادات ممكن يكون تحت الشاشة: القايمة بتبني اللي في الشاشة بس،
/// فـ`find.descendant` مش بيلاقي صف مش مبني. بننزل عليه الأول.
Future<void> _scrollTo(WidgetTester tester, String label) async {
  final Finder target = find.text(label);
  if (target.evaluate().isNotEmpty) return;
  await tester.scrollUntilVisible(
    target,
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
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

  testWidgets('زرار البحث بيفتح حقل ويفلتر الصفوف', (tester) async {
    await _pump(tester);
    // القايمة كاملة الأول.
    Finder row(String t) => find.descendant(
        of: find.byType(SettingsTile), matching: find.text(t));
    expect(row('الخصوصية'), findsOneWidget);
    await _scrollTo(tester, 'المظهر');
    expect(row('المظهر'), findsOneWidget);

    await tester.tap(find.byTooltip('بحث في الإعدادات'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'المظهر');
    await tester.pumpAndSettle();

    await _scrollTo(tester, 'المظهر');
    expect(row('المظهر'), findsOneWidget, reason: 'الصف المطابق لازم يفضل');
    expect(row('الخصوصية'), findsNothing,
        reason: 'الصفوف اللي مش مطابقة بتتشال');
    expect(find.text('الحساب والخصوصية'), findsNothing,
        reason: 'عنوان القسم بيتشال لو مفيش صف مطابق جواه');
    // البروفايل وكارت المطوّر وزر الخروج مش جزء من نتايج البحث.
    expect(row('تسجيل الخروج'), findsNothing);
  });

  testWidgets('البحث بيلاقي بكلمة من الشرح مش العنوان بس', (tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('بحث في الإعدادات'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'الخلفية');
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(SettingsTile), matching: find.text('المحادثات')),
        findsOneWidget,
        reason: '«الخلفية وحجم الخط» شرح صف المحادثات');
  });

  testWidgets('مفيش نتايج: رسالة واضحة بدل قايمة فاضية', (tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('بحث في الإعدادات'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'زززز');
    await tester.pumpAndSettle();

    expect(find.text('مفيش إعداد بالاسم ده'), findsOneWidget);
    expect(find.byType(SettingsTile), findsNothing);
    expect(find.textContaining('زززز'), findsWidgets);
  });

  testWidgets('قفل البحث بيرجّع كل حاجة زي ما كانت', (tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('بحث في الإعدادات'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'المظهر');
    await tester.pumpAndSettle();

    // زرار القفل في حقل البحث.
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(
        find.descendant(
            of: find.byType(SettingsTile), matching: find.text('الخصوصية')),
        findsOneWidget);
    await _scrollTo(tester, 'المظهر');
    expect(
        find.descendant(
            of: find.byType(SettingsTile), matching: find.text('المظهر')),
        findsOneWidget);
    expect(find.byTooltip('بحث في الإعدادات'), findsOneWidget);
  });
}
