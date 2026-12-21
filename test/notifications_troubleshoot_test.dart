import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/settings/notifications_troubleshoot_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// شاشة «الإشعارات مش بتوصل» — خطوات شاومي (MIUI).
///
/// ليه الاختبار ده؟ الإشعارات على شاومي مش بتوصل غير لما المستخدم يعمل
/// تلات حاجات في تلات إعدادات مختلفة. الشاشة لازم:
///   • تبان بخطوات شاومي على جهاز شاومي/ريد مي/بوكو.
///   • متقولش خطوات شاومي على جهاز تاني.
///   • زرار إعفاء البطارية ينادي حوار النظام فعلًا ويقرا النتيجة.
///   • زرار التشغيل التلقائي لما النظام يرفض يفتحه، يقول للمستخدم يعمله بنفسه.
class _FakeGateway implements PermissionGateway {
  _FakeGateway({
    this.vendor = DeviceVendor.unknown,
    this.autostartOpened = true,
  });

  DeviceVendor vendor;
  bool batteryIgnored = false;
  bool autostartOpened;

  int batteryRequests = 0;
  int autostartOpens = 0;
  int notificationSettingsOpens = 0;

  @override
  Future<PermissionState> status(AppPermission permission) async =>
      PermissionState.granted;

  @override
  Future<PermissionState> request(AppPermission permission) async =>
      PermissionState.granted;

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> openNotificationSettings() async {
    notificationSettingsOpens++;
  }

  @override
  Future<bool> openAutostartSettings() async {
    autostartOpens++;
    return autostartOpened;
  }

  @override
  Future<DeviceVendor> deviceVendor() async => vendor;

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => batteryIgnored;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {
    batteryRequests++;
    batteryIgnored = true;
  }
}

const DeviceVendor _xiaomi = DeviceVendor(
  manufacturer: 'Xiaomi',
  brand: 'Redmi',
  sdkInt: 34,
);

Widget _app(PermissionService service) => MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: NotificationsTroubleshootScreen(service: service),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('جهاز شاومي: الخطوات التلاتة ظاهرة', (tester) async {
    final gateway = _FakeGateway(vendor: _xiaomi);
    await tester.pumpWidget(_app(PermissionService(gateway: gateway)));
    await tester.pumpAndSettle();

    expect(find.text('خطوات شاومي (MIUI)'), findsOneWidget);
    expect(find.text('١. إعفاء البطارية'), findsOneWidget);
    expect(find.text('٢. التشغيل التلقائي'), findsOneWidget);
    // العنوان اتقصّر في الموجة: «٣. اقفل التطبيق» (كان بيتقطع في الصف).
    expect(find.text('٣. اقفل التطبيق'), findsOneWidget);
    // الشرح بيقول للمستخدم هو فين الإعداد بالظبط.
    expect(
      find.textContaining('إدارة التطبيقات'),
      findsWidgets,
      reason: 'من غير مسار الإعدادات الخطوة مش قابلة للتنفيذ',
    );
  });

  testWidgets('جهاز مش شاومي: مفيش خطوات MIUI', (tester) async {
    final gateway = _FakeGateway(
      vendor: const DeviceVendor(
        manufacturer: 'Samsung',
        brand: 'samsung',
        sdkInt: 34,
      ),
    );
    await tester.pumpWidget(_app(PermissionService(gateway: gateway)));
    await tester.pumpAndSettle();

    expect(find.text('خطوات شاومي (MIUI)'), findsNothing);
    expect(find.text('٢. التشغيل التلقائي'), findsNothing);
    expect(find.text('إعفاء البطارية'), findsOneWidget);
  });

  testWidgets('زرار إعفاء البطارية بينادي حوار النظام ويورّي الحالة', (tester) async {
    final gateway = _FakeGateway(vendor: _xiaomi);
    await tester.pumpWidget(_app(PermissionService(gateway: gateway)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('١. إعفاء البطارية'));
    await tester.pumpAndSettle();

    expect(gateway.batteryRequests, 1);
    // الحالة بتتقرا بعد الرجوع من حوار النظام (صف الإذن كمان بيقول «مفعّل»).
    expect(find.text('مفعّل'), findsWidgets, reason: 'الحالة بتتقرا بعد الرجوع');
  });

  testWidgets('التشغيل التلقائي: لو النظام ما فتحش الشاشة، بنقول للمستخدم يعملها بنفسه',
      (tester) async {
    final gateway = _FakeGateway(vendor: _xiaomi, autostartOpened: false);
    await tester.pumpWidget(_app(PermissionService(gateway: gateway)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('٢. التشغيل التلقائي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300)); // design-lint: ok (مؤقت اختبار، مش حركة)

    expect(gateway.autostartOpens, 1);
    expect(find.textContaining('التشغيل التلقائي'), findsWidgets);
  });
}
