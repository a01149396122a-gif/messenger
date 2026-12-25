import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/features/profile/delete_account_screen.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/settings/app_lock_settings_screen.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/features/settings/chats_settings_screen.dart';
import 'package:messenger/features/settings/data_storage_screen.dart';
import 'package:messenger/features/settings/help_screen.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/features/settings/privacy_contacts_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/features/settings/settings_kit.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/settings/settings_widgets.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/design/widgets/app_header.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

/// جرد شاشات الإعدادات بالقياس: كل صف، نوعه، ارتفاعه المرسوم، عنوانه،
/// شراحه، وأيقونته — بيتكتب في /tmp/settings_inventory.json.
///
/// ده أداة قياس بس، مش تست سلوك: مفيش تعديل على الشاشات.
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

class _Row {
  _Row(this.type, this.title, this.subtitle, this.height, this.extra);
  final String type;
  final String? title;
  final String? subtitle;
  final double height;
  final Map<String, Object?> extra;
  Map<String, Object?> toJson() => <String, Object?>{
        'type': type,
        'title': title,
        'subtitle': subtitle,
        'height': double.parse(height.toStringAsFixed(2)),
        ...extra,
      };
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

  final screens = <String, Widget Function(FakeRepository)>{
    'settings_main': (r) => SettingsScreen(
          repository: r,
          auth: AuthService(),
          me: _me,
          onSignOut: () async {},
        ),
    'account': (r) => AccountSettingsScreen(
          repository: r,
          auth: AuthService(),
          me: _me,
          initialName: _me.displayName,
        ),
    'privacy': (r) => PrivacySettingsScreen(repository: r),
    'notifications': (r) => const NotificationsSettingsScreen(),
    'data_storage': (r) => DataStorageScreen(repository: r),
    'appearance': (r) => const AppearanceScreen(),
    'chats': (r) => ChatsSettingsScreen(repository: r),
    'privacy_contacts': (r) => PrivacyContactsScreen(repository: r),
    'blocked': (r) => BlockedUsersScreen(repository: r),
    'delete_account': (r) => DeleteAccountScreen(auth: AuthService()),
    'help': (r) => const HelpScreen(),
    'app_lock': (r) => const AppLockSettingsScreen(),
  };

  testWidgets('جرد شاشات الإعدادات', (tester) async {
    final out = <String, Object?>{};
    for (final entry in screens.entries) {
      tester.view.physicalSize = const Size(390, 844);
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
        home: entry.value(_repository()),
      ));
      await tester.pumpAndSettle();

      final rows = <_Row>[];

      void collect<T extends Widget>(
          String label, String? Function(T) title, String? Function(T) sub,
          Map<String, Object?> Function(T) extra) {
        final finder = find.byType(T);
        final widgets = tester.widgetList<T>(finder).toList();
        final elements = finder.evaluate().toList();
        for (var i = 0; i < widgets.length; i++) {
          final box = elements[i].renderObject as RenderBox?;
          if (box == null) continue;
          rows.add(_Row(label, title(widgets[i]), sub(widgets[i]),
              box.size.height, extra(widgets[i])));
        }
      }

      collect<SettingsTile>(
          'SettingsTile', (w) => w.title, (w) => w.subtitle,
          (w) => <String, Object?>{
                'chevron': w.showChevron,
                'value': w.value,
                'icon': w.icon.codePoint,
                'iconColor': w.iconColor?.toARGB32(),
                'onTap': w.onTap != null,
              });
      collect<SettingsSwitchTile>('SettingsSwitchTile', (w) => w.title,
          (w) => w.subtitle, (w) => <String, Object?>{'value': w.value});
      collect<SettingsRadioTile>('SettingsRadioTile', (w) => w.title,
          (w) => w.subtitle, (w) => <String, Object?>{'selected': w.value == w.groupValue});
      collect<SettingsKitTile>('SettingsKitTile', (w) => w.title,
          (w) => w.subtitle, (w) => <String, Object?>{
            'chevron': w.showChevron,
            'value': w.value,
            'icon': w.icon.codePoint,
            'onTap': w.onTap != null,
          });
      collect<SettingsKitSwitch>('SettingsKitSwitch', (w) => w.title,
          (w) => w.subtitle, (w) => <String, Object?>{'value': w.value});
      collect<SettingsKitRadio>('SettingsKitRadio', (w) => w.title,
          (w) => w.subtitle, (w) => <String, Object?>{'selected': w.value == w.groupValue});

      // الخطوط الفاصلة.
      final dividers = find.byType(Divider).evaluate().toList();
      final dividerInfo = <String, Object?>{};
      if (dividers.isNotEmpty) {
        final d = dividers.first.renderObject as RenderBox;
        dividerInfo['count'] = dividers.length;
        dividerInfo['height'] = d.size.height;
        dividerInfo['width'] = d.size.width;
      }

      // مقاسات مشتركة: الهيدر، عنوان القسم، وحجم الأيقونة في أول صف.
      double? headerHeight;
      final header = find.byType(AppHeader);
      if (header.evaluate().isNotEmpty) {
        headerHeight =
            (header.evaluate().first.renderObject as RenderBox).size.height;
      }
      double? iconSize;
      final icons = find.byType(Icon).evaluate().toList();
      for (final e in icons) {
        final w = e.widget as Icon;
        if (w.size != null && w.size! >= 18) {
          iconSize = w.size;
          break;
        }
      }

      out[entry.key] = <String, Object?>{
        'rows': rows.map((r) => r.toJson()).toList(),
        'dividers': dividerInfo,
        'header_height': headerHeight,
        'first_icon_size': iconSize,
      };
    }
    File('/tmp/settings_inventory.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
    // ignore: avoid_print
    print('INVENTORY ${out.keys.length} screens');
  });
}
