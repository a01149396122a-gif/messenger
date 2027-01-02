import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// حالات التحميل والفشل في شاشة الخصوصية: سكيليتون أثناء التحميل، وزر
/// إعادة محاولة عند الفشل بيرجع يجيب البيانات فعلًا.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

/// مستودع بيتحكم في توقيت/نجاح قراءة الخصوصية.
class _ControlledRepository extends FakeRepository {
  _ControlledRepository({required super.me});

  Completer<PrivacySettings>? gate;
  Object? error;
  int loads = 0;

  @override
  Future<PrivacySettings> loadPrivacySettings({bool forceRefresh = false}) {
    loads++;
    final err = error;
    if (err != null) return Future<PrivacySettings>.error(err);
    final g = gate;
    if (g != null) return g.future;
    return super.loadPrivacySettings(forceRefresh: forceRefresh);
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

Future<void> _pump(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (context, widget) => Directionality(
      textDirection: TextDirection.rtl,
      child: widget ?? const SizedBox.shrink(),
    ),
    home: PrivacySettingsScreen(repository: repo),
  ));
  await tester.pump();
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

  testWidgets('أثناء التحميل مفيش صفوف ولا زر فشل', (tester) async {
    final repo = _ControlledRepository(me: _me)
      ..gate = Completer<PrivacySettings>();
    await _pump(tester, repo);
    expect(find.text('آخر ظهور'), findsNothing);
    expect(find.text('الخصوصية محمّلتش. جرّب تاني'), findsNothing);

    repo.gate!.complete(const PrivacySettings());
    await tester.pumpAndSettle();
    expect(find.text('آخر ظهور'), findsOneWidget,
        reason: 'بعد ما التحميل يخلص لازم تظهر الصفوف');
  });

  testWidgets('الفشل بيعرض زر إعادة محاولة بيرجع يجيب البيانات', (tester) async {
    final repo = _ControlledRepository(me: _me)
      ..error = const SocketException('no network');
    await _pump(tester, repo);
    await tester.pumpAndSettle();
    expect(find.text('الخصوصية محمّلتش. جرّب تاني'), findsOneWidget);
    expect(repo.loads, 1);

    repo.error = null;
    await tester.tap(find.text('الخصوصية محمّلتش. جرّب تاني'));
    await tester.pumpAndSettle();
    expect(repo.loads, 2, reason: 'الزر لازم يعيد المحاولة فعلًا');
    expect(find.text('آخر ظهور'), findsOneWidget,
        reason: 'بعد نجاح المحاولة التانية الصفوف تظهر');
  });
}
