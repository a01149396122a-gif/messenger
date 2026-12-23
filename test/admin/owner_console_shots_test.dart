import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/admin/owner_console_repository.dart';
import 'package:messenger/features/admin/owner_console_screen.dart';
import 'package:messenger/features/admin/remote_config_payload.dart';
import 'package:messenger/theme/app_theme.dart';

/// لقطات مراجعة لوحة تحكم المالك على مقاسين: 412 (موبايل عادي) و320
/// (أصغر موبايل). الغرض إن المالك يشوف الشكل قبل أي دمج، مش اختبار وظيفي.
///
///   flutter test test/admin/owner_console_shots_test.dart --update-goldens

String get _sdkFonts {
  final String? fromEnv = Platform.environment['FLUTTER_ROOT'];
  final String root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

File get _arabic => File('/tmp/fonts/NotoSansArabic.ttf');
bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() && _arabic.existsSync();

Future<void> _loadFonts() async {
  final File icons = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final FontLoader l = FontLoader('MaterialIcons');
    l.addFont(Future<ByteData>.value(ByteData.view(icons.readAsBytesSync().buffer)));
    await l.load();
  }
  final FontLoader roboto = FontLoader('Roboto');
  for (final String w in <String>['Regular', 'Medium', 'Bold']) {
    final File f = File('$_sdkFonts/Roboto-$w.ttf');
    if (f.existsSync()) {
      roboto.addFont(Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)));
    }
  }
  if (_arabic.existsSync()) {
    roboto.addFont(Future<ByteData>.value(ByteData.view(_arabic.readAsBytesSync().buffer)));
  }
  await roboto.load();

  final FontLoader cairo = FontLoader('Cairo');
  bool has = false;
  for (final String w in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final File f = File('assets/fonts/cairo/Cairo-$w.ttf');
    if (!f.existsSync()) continue;
    has = true;
    cairo.addFont(Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)));
  }
  if (has) await cairo.load();

  final FontLoader testFont = FontLoader('FlutterTest');
  if (_arabic.existsSync()) {
    testFont.addFont(Future<ByteData>.value(ByteData.view(_arabic.readAsBytesSync().buffer)));
    await testFont.load();
  }
}

Map<String, dynamic> _payload() => <String, dynamic>{
  'maintenance': <String, dynamic>{'enabled': false, 'message_ar': 'صيانة سريعة.'},
  'version_gate': <String, dynamic>{
    'min_build': 180,
    'latest_build': 191,
    'update_url': '',
    'message_ar': 'إصدار جديد.',
  },
  'branding': <String, dynamic>{
    'app_title': 'رسايل',
    'developer_name': 'الإمبراطور',
    'support_whatsapp': '+201120269070',
    'accent_hex': '#00E5FF',
    'gold_hex': '#FFC857',
    'hero_banner_url': '',
    'hero_banner_version': 1,
    'chat_wallpaper_url': '',
    'chat_wallpaper_version': 1,
    'splash_overlay_url': '',
    'splash_overlay_version': 1,
    'launcher_icon_alias': 'default',
  },
  'limits': <String, dynamic>{
    'max_voice_seconds': 600,
    'max_media_mb': 25,
    'edit_window_seconds': 900,
    'delete_everyone_seconds': 3600,
    'story_ttl_hours': 24,
    'max_forward_chats': 5,
    'notif_banner_ms': 4500,
  },
  'flags': <String, dynamic>{
    'voice_lock_enabled': true,
    'stories_enabled': true,
    'calls_enabled': true,
    'stickers_enabled': true,
    'dynamic_notif_enabled': true,
    'inline_quick_reply': true,
    'registration_open': true,
  },
  'rollouts': <String, dynamic>{'new_voice_ecg': 100, 'experimental_theme_skin': 0},
};

class _Fake implements OwnerConsoleRepository {
  _Fake({required this.owner});
  final bool owner;

  @override
  Future<bool> verifyIsOwner() async => owner;

  @override
  Future<RemoteConfigSnapshot> loadRemoteConfig() async =>
      RemoteConfigSnapshot(version: 3, payload: _payload());

  @override
  Future<RemoteConfigSnapshot> saveRemoteConfigPayload(Map<String, dynamic> p) async =>
      RemoteConfigSnapshot(version: 4, payload: p);

  @override
  Future<List<ClientErrorLogEntry>> recentErrorLogs({required int limit}) async =>
      <ClientErrorLogEntry>[
        ClientErrorLogEntry(
          id: 'r1',
          appBuild: 191,
          deviceModel: 'Infinix X683',
          osVersion: 'Android 13',
          screenName: 'chat_screen',
          errorMessage: 'RenderFlex overflowed by 12 pixels',
          createdAt: DateTime(2026, 12, 22, 9, 30),
        ),
        ClientErrorLogEntry(
          id: 'r2',
          appBuild: 191,
          deviceModel: 'Infinix X683',
          osVersion: 'Android 13',
          screenName: 'voice_record',
          errorMessage: 'LateInitializationError: _player',
          createdAt: DateTime(2026, 12, 22, 21, 5),
        ),
      ];
}

Widget _app(Widget home) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: AppTheme.dark(),
  builder: (BuildContext context, Widget? child) => Directionality(
    textDirection: TextDirection.rtl,
    child: DefaultTextStyle.merge(
      style: const TextStyle(fontFamily: 'Cairo'),
      child: child ?? const SizedBox.shrink(),
    ),
  ),
  home: home,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required Size size,
    required Widget Function() build,
    Future<void> Function(WidgetTester)? then,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(build()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    if (then != null) {
      await then(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  const Size phone = Size(412, 915);
  const Size small = Size(320, 720);

  testWidgets('owner console control 412', skip: !_fontsReady, (WidgetTester t) async {
    await shoot(t, 'owner_console_control_412', size: phone,
        build: () => OwnerConsoleScreen(repository: _Fake(owner: true)));
  });

  testWidgets('owner console branding 412', skip: !_fontsReady, (WidgetTester t) async {
    await shoot(t, 'owner_console_branding_412', size: phone,
        build: () => OwnerConsoleScreen(repository: _Fake(owner: true)),
        then: (WidgetTester t) async {
          await t.tap(find.text('الهوية'));
          await t.pump(const Duration(milliseconds: 500));
        });
  });

  testWidgets('owner console rollouts 412', skip: !_fontsReady, (WidgetTester t) async {
    await shoot(t, 'owner_console_rollouts_412', size: phone,
        build: () => OwnerConsoleScreen(repository: _Fake(owner: true)),
        then: (WidgetTester t) async {
          await t.tap(find.text('الإطلاق'));
          await t.pump(const Duration(milliseconds: 500));
        });
  });

  testWidgets('owner console logs 412', skip: !_fontsReady, (WidgetTester t) async {
    await shoot(t, 'owner_console_logs_412', size: phone,
        build: () => OwnerConsoleScreen(repository: _Fake(owner: true)),
        then: (WidgetTester t) async {
          await t.tap(find.text('الأعطال'));
          await t.pump(const Duration(milliseconds: 500));
        });
  });

  testWidgets('owner console blocked 412', skip: !_fontsReady, (WidgetTester t) async {
    await shoot(t, 'owner_console_blocked_412', size: phone,
        build: () => OwnerConsoleScreen(repository: _Fake(owner: true)),
        then: (WidgetTester t) async {
          await t.enterText(find.widgetWithText(TextFormField, 'أقل إصدار مسموح'), '200');
          await t.pump();
          await t.tap(find.text('حفظ'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 400));
        });
  });

  testWidgets('owner console denied 412', skip: !_fontsReady, (WidgetTester t) async {
    await shoot(t, 'owner_console_denied_412', size: phone,
        build: () => OwnerConsoleScreen(repository: _Fake(owner: false)));
  });

  testWidgets('owner console control 320', skip: !_fontsReady, (WidgetTester t) async {
    await shoot(t, 'owner_console_control_320', size: small,
        build: () => OwnerConsoleScreen(repository: _Fake(owner: true)));
  });
}
