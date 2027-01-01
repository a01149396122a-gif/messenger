import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/settings/privacy_contacts_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// نص طويل جوه القوايم: اسم جهة اتصال خصوصية طويل جدًا على أضيق عرض
/// وأكبر مقياس نص — لازم يتقص بنقاط مش يطلع بره الصف.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

const AppUser _longName = AppUser(
  id: 'long',
  username: 'abdullah_alqahtani_1998_very_long_username',
  displayName: 'عبدالله محمد أحمد عبد الرحمن عبد الله الواحد الأنصاري',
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
    AppSettings.instance.textScale.value = 1.3;
    ThemeModeService.instance.mode.value = ThemeMode.dark;
  });

  testWidgets('اسم طويل في جهات اتصال الخصوصية على ٣٢٠ ومقياس ١.٣',
      (tester) async {
    tester.view.physicalSize = const Size(320, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(me: _me)..privacyContacts.add(_longName);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, widget) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.3)),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: widget ?? const SizedBox.shrink(),
        ),
      ),
      home: PrivacyContactsScreen(repository: repo),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull,
        reason: 'الاسم الطويل ميعملش overflow على ٣٢٠ بمقياس ١.٣');
    expect(find.text(_longName.displayName), findsOneWidget);
  });
}
