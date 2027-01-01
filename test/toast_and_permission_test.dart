import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/features/chat/chat_snack.dart';
import 'package:messenger/features/permissions/permission_prompt.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/theme/app_theme.dart';


/// رسالة الميك كانت بتظهر fixed وتغطي الكومبوزر بالكامل، وبتختفي في 4
/// ثواني من غير زرار.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('رسالة الشات فوق الكومبوزر، 6 ثواني، ومعاها زرار', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: Column(
          children: <Widget>[
            const Expanded(child: SizedBox()),
            // كومبوزر وهمي بارتفاع 72 عشان نقيس فوقه.
            SizedBox(
              height: 72,
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showChatSnack(
                    context,
                    'الإذن مرفوض — افتح إعدادات المتصفح واسمح بالميك',
                    bottomInset: 72,
                    actionLabel: 'الإعدادات',
                  ),
                  child: const Text('ميك'),
                ),
              ),
            ),
          ],
        ),
      ),
    ));

    await tester.tap(find.text('ميك'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final snack = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snack.behavior, SnackBarBehavior.floating);
    expect(snack.duration.inSeconds, greaterThanOrEqualTo(6));
    expect(snack.action, isNotNull);

    // بنقيس نص الرسالة نفسه: صندوق الـSnackBar بيمتد لهامشه.
    final text = tester.getRect(
      find.text('الإذن مرفوض — افتح إعدادات المتصفح واسمح بالميك'),
    );
    expect(text.bottom, lessThanOrEqualTo(800 - 72),
        reason: 'الرسالة بتغطي الكومبوزر (قاعها ${text.bottom})');
  });

  testWidgets('ديالوج شرح الإذن بيظهر مرة واحدة بس', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // منصة مش بتقول الحالة (زي الويب) — ده المسار اللي كان بيعرض الشرح
    // مع كل ضغطة.
    final service = PermissionService(gateway: _UnknownGateway());
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => askForPermission(
                    context,
                    AppPermission.microphone,
                    service: service,
                  ),
              child: const Text('اطلب'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('اطلب'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget, reason: 'الشرح ما ظهرش أول مرة');
    await tester.tap(find.textContaining('تمام').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('اطلب'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing,
        reason: 'الشرح ظهر تاني — المفروض مرة واحدة');
    expect(await service.hasAsked(AppPermission.microphone), isTrue);
  });
}

/// بوابة بترمي زي المنصة اللي مش بتعرف الحالة (الويب): PermissionService
/// بيلقط الاستثناء ويرجّع null.
class _UnknownGateway implements PermissionGateway {
  @override
  Future<PermissionState> status(AppPermission permission) =>
      Future<PermissionState>.error(UnimplementedError('unknown platform'));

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
  Future<bool> isIgnoringBatteryOptimizations() async => false;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}
