import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/settings/notifications_troubleshoot_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لقطات شاشة «الإشعارات مش بتوصل» عشان تتراجع بالعين: خطوات شاومي لازم
/// تبان كاملة على ٣٢٠ عرض من غير قطع، والجهاز اللي مش شاومي مايشوفهاش.
class _Gateway implements PermissionGateway {
  _Gateway(this.vendor, {this.battery = false});
  final DeviceVendor vendor;
  final bool battery;

  @override
  Future<PermissionState> status(AppPermission permission) async =>
      PermissionState.granted;
  @override
  Future<PermissionState> request(AppPermission permission) async =>
      PermissionState.granted;
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> openNotificationSettings() async {}
  @override
  Future<bool> openAutostartSettings() async => true;
  @override
  Future<DeviceVendor> deviceVendor() async => vendor;
  @override
  Future<bool> isIgnoringBatteryOptimizations() async => battery;
  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

Future<void> _shot(WidgetTester tester, GlobalKey key, String name) async {
  final dir = Directory('/downloads');
  if (!dir.existsSync()) return;
  final boundary = key.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary) return;
  ByteData? data;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
  });
  if (data == null) return;
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

Future<void> _pump(WidgetTester tester, GlobalKey key, DeviceVendor vendor) async {
  tester.view.physicalSize = const Size(320, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: RepaintBoundary(
        key: key,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: NotificationsTroubleshootScreen(
            service: PermissionService(gateway: _Gateway(vendor)),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('لقطة: شاشة الإصلاح على شاومي', (tester) async {
    final key = GlobalKey();
    await _pump(
      tester,
      key,
      const DeviceVendor(manufacturer: 'Xiaomi', brand: 'Redmi', sdkInt: 34),
    );
    await _shot(tester, key, 'notif-help-xiaomi');
  });

  testWidgets('لقطة: شاشة الإصلاح على جهاز تاني', (tester) async {
    final key = GlobalKey();
    await _pump(
      tester,
      key,
      const DeviceVendor(manufacturer: 'Samsung', brand: 'samsung', sdkInt: 34),
    );
    await _shot(tester, key, 'notif-help-other');
  });
}
