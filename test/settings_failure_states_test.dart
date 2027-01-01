import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/settings/media_settings_screens.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// حالات الفشل في البيانات والتخزين والإشعارات: الشاشة بتفضل شغالة ومش
/// بتقول للمستخدم حاجة مش صحيحة.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

class _FailingRepository extends FakeRepository {
  _FailingRepository({required super.me});

  @override
  Future<PrivacySettings> loadPrivacySettings(
          {bool forceRefresh = false}) async =>
      throw const SocketException('no network');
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

Future<void> _pump(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(390, 1800);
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

  testWidgets('البيانات والتخزين: فشل قراءة الإعدادات مبيوقّعش الشاشة',
      (tester) async {
    // التحميل التلقائي بقى في صفحته جوه «المحادثات»؛ نفس الشرط: صفوفه
    // محلية، ففشل قراءة إعدادات الخصوصية من السيرفر ميكسرهاش.
    await _pump(tester,
        MediaAutoDownloadScreen(repository: _FailingRepository(me: _me)));
    expect(tester.takeException(), isNull,
        reason: 'فشل السيرفر ميكسرش الشاشة');
    expect(find.text('الصور والملصقات'), findsOneWidget,
        reason: 'الصفوف المحلية بتفضل شغالة حتى لو السيرفر فشل');
  });

  testWidgets('الإشعارات: حالة إذن غير معروفة مش بتتقري كـ«مفعّل»',
      (tester) async {
    await _pump(tester, const NotificationsSettingsScreen());
    expect(find.text('إشعارات النظام'), findsOneWidget);
    // منصة مش مدعومة (مفيش قناة) → الحالة null، فالصف ميقولش «مفعّل».
    expect(find.text('مفعّل'), findsNothing,
        reason: 'مينفعش نقول للمستخدم إن الإشعارات مفعّلة وإحنا مش عارفين');
    expect(tester.takeException(), isNull);
  });
}
