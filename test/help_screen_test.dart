import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/settings/help_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// منصة بترد على الميكروفون والصور، وبترمي على الإشعارات — يعني الإشعارات
/// هي الوحيدة اللي المفروض تبان «مش متاح على الجهاز ده».
class _PartialGateway extends PermissionGateway {
  @override
  Future<PermissionState> status(AppPermission permission) async {
    if (permission == AppPermission.notifications) {
      throw UnsupportedError('no platform channel');
    }
    return permission == AppPermission.microphone
        ? PermissionState.granted
        : PermissionState.denied;
  }

  @override
  Future<PermissionState> request(AppPermission permission) async =>
      PermissionState.denied;

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<bool> openAutostartSettings() async => false;

  @override
  Future<DeviceVendor> deviceVendor() async => DeviceVendor.unknown;

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => true;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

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
  for (final path in weights) {
    // الخطوط اتشالت من الريبو (التطبيق بياخد خط النظام)، فلو الملف مش
    // موجود بنكمّل بخط الاختبار الافتراضي بدل ما الاختبار يقع.
    final file = File(path);
    if (!file.existsSync()) continue;
    loader.addFont(Future<ByteData>.value(
      ByteData.view(file.readAsBytesSync().buffer),
    ));
  }
  await loader.load();
}

void main() {
  setUpAll(_loadAppFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PackageInfo.setMockInitialValues(
      appName: 'رسايل',
      packageName: 'com.abdullah.messenger',
      version: '0.3.46',
      buildNumber: '66',
      buildSignature: '',
    );
  });

  testWidgets('المساعدة فيها أسئلة وإصدار وحالة أذونات حقيقية',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: HelpScreen(
        service: PermissionService(
          gateway: _PartialGateway(),
          preferences: () async =>
              SharedPreferences.getInstance(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('مش لاقي رسالة وصلتني'), findsOneWidget);
    expect(find.text('مفعّل'), findsOneWidget);
    expect(find.text('مقفول'), findsOneWidget);
    expect(find.text('مش متاح على الجهاز ده'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('0.3.46+66'), 200);
    expect(find.text('0.3.46+66'), findsOneWidget);
  });

  testWidgets('لقطة شاشة للمساعدة', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: HelpScreen(
        service: PermissionService(
          gateway: _PartialGateway(),
          preferences: () async => SharedPreferences.getInstance(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('audit/help.png'),
    );
  });

  testWidgets('الأسئلة بتفتح وتقفل', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: HelpScreen(
        service: PermissionService(
          gateway: _PartialGateway(),
          preferences: () async => SharedPreferences.getInstance(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('افتح المحادثة واسحب لتحت'), findsNothing);
    await tester.tap(find.text('مش لاقي رسالة وصلتني'));
    await tester.pumpAndSettle();
    expect(find.textContaining('افتح المحادثة واسحب لتحت'), findsOneWidget);
  });
}
