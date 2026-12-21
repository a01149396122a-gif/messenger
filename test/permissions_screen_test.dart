import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/permissions/permission_prompt.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/permissions/permissions_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubGateway implements PermissionGateway {
  _StubGateway(this.states);

  final Map<AppPermission, PermissionState> states;
  final DeviceVendor vendor = DeviceVendor.unknown;
  int settingsCalls = 0;

  @override
  Future<PermissionState> status(AppPermission permission) async =>
      states[permission] ?? PermissionState.denied;

  @override
  Future<PermissionState> request(AppPermission permission) async =>
      states[permission] ?? PermissionState.denied;

  @override
  Future<void> openAppSettings() async {
    settingsCalls++;
  }

  @override
  Future<void> openNotificationSettings() async {
    settingsCalls++;
  }

  @override
  Future<bool> openAutostartSettings() async => true;

  @override
  Future<DeviceVendor> deviceVendor() async => vendor;

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => false;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

/// بوابة زي الويب: كل نداء بيرمي، فالحالة بترجع null (مش معروفة).
class _UnsupportedGateway implements PermissionGateway {
  const _UnsupportedGateway();

  @override
  Future<PermissionState> status(AppPermission permission) async =>
      throw UnsupportedError('no platform channel');

  @override
  Future<PermissionState> request(AppPermission permission) async =>
      throw UnsupportedError('no platform channel');

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<bool> openAutostartSettings() async => false;

  @override
  Future<DeviceVendor> deviceVendor() async => DeviceVendor.unknown;

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => false;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('شاشة الأذونات بتعرض حالة كل إذن', (tester) async {
    final gateway = _StubGateway(<AppPermission, PermissionState>{
      AppPermission.notifications: PermissionState.granted,
      AppPermission.microphone: PermissionState.denied,
      AppPermission.photos: PermissionState.permanentlyDenied,
    });

    await tester.pumpWidget(
      MaterialApp(
        home: PermissionsScreen(
          service: PermissionService(gateway: gateway),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // الكروت أطول من ٦٠٠px (تست فيوبورت)، والـListView بيبني اللي في
    // نطاق الكاش بس — فبننزل لكل صف قبل ما نتأكد إنه موجود.
    // الميكروفون والكاميرا: الستاب بيرجّع «مرفوض» لأي إذن مش في الخريطة.
    const closed = 'مقفول — ينفع تطلبه تاني';
    final expected = <String, String>{
      'الإشعارات': 'مفتوح',
      'الميكروفون': closed,
      'الصور': 'مقفول نهائيًا — من إعدادات النظام',
      'الكاميرا': closed,
    };
    for (final entry in expected.entries) {
      await tester.scrollUntilVisible(find.text(entry.key), 160);
      await tester.pumpAndSettle();
      expect(find.text(entry.key), findsOneWidget);
      // الشارة جوه نفس الكارت: بنقصر البحث على عمود الكارت عشان
      // كروت تانية ممكن تكون ظاهرة في نفس اللحظة بنفس النص.
      final card = find
          .ancestor(of: find.text(entry.key), matching: find.byType(Column))
          .first;
      expect(find.descendant(of: card, matching: find.text(entry.value)),
          findsOneWidget);
    }
  });



  testWidgets('حالة مش معروفة: السطر بيشرح إزاي يفعّل الإذن مش بيقفل',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PermissionsScreen(
          service: PermissionService(gateway: const _UnsupportedGateway()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مش متاح على الجهاز ده'), findsNothing);
    expect(find.text('بيتطلب وقت الاستخدام'), findsWidgets);

    // القسم ٨ حوّل الصف لكارت بزرار صريح: «مفتوح — إزاي أقفله» أو
    // «فعّل الإذن». الإشعارات أول كارت في الترتيب، فبندوس زراره.
    final notifCard = find
        .ancestor(
          of: find.text('الإشعارات'),
          matching: find.byType(Container),
        )
        .first;
    await tester.tap(
      find.descendant(of: notifCard, matching: find.byType(FilledButton)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PermissionDialog), findsOneWidget);
    expect(find.text('تمام'), findsOneWidget);
  });

  testWidgets('إذن مفتوح: الضغط بيشرح إزاي يتقفل من إعدادات النظام',
      (tester) async {
    final gateway = _StubGateway(<AppPermission, PermissionState>{
      AppPermission.notifications: PermissionState.granted,
      AppPermission.microphone: PermissionState.granted,
      AppPermission.photos: PermissionState.granted,
    });
    await tester.pumpWidget(
      MaterialApp(
        home: PermissionsScreen(service: PermissionService(gateway: gateway)),
      ),
    );
    await tester.pumpAndSettle();

    // القسم ٨ حوّل الصف لكارت بزرار صريح: «مفتوح — إزاي أقفله» أو
    // «فعّل الإذن». الإشعارات أول كارت في الترتيب، فبندوس زراره.
    final notifCard = find
        .ancestor(
          of: find.text('الإشعارات'),
          matching: find.byType(Container),
        )
        .first;
    await tester.tap(
      find.descendant(of: notifCard, matching: find.byType(FilledButton)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PermissionDialog), findsOneWidget);
    expect(find.text('افتح الإعدادات'), findsOneWidget);
  });
}
