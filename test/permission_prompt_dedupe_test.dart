import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/permissions/permission_prompt.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// منصة وهمية بسيطة: الحالة اللي بنرد بيها على الاستعلام، والإجابة وقت الطلب.
class _FakeGateway implements PermissionGateway {
  _FakeGateway({this.current = PermissionState.denied});

  PermissionState current;
  PermissionState answer = PermissionState.granted;
  int statusCalls = 0;
  int requestCalls = 0;

  @override
  Future<PermissionState> status(AppPermission permission) async {
    statusCalls++;
    return current;
  }

  @override
  Future<PermissionState> request(AppPermission permission) async {
    requestCalls++;
    current = answer;
    return answer;
  }

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<bool> openAutostartSettings() async => true;

  @override
  Future<DeviceVendor> deviceVendor() async => DeviceVendor.unknown;

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => false;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

/// حوارين إذن فوق بعض = «تمام» بيبان مش شغال.
///
/// ده اللي حصل على الجهاز: شاشة المكالمة طلبت المايك مرتين في نفس اللحظة
/// (مرة من `initState` ومرة من أول تحديث حالة). الحوار التاني كان بيغطي
/// الأول، والمستخدم يدوس «تمام» في التاني ويفضل الأول ظاهر.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('طلبين متزامنين لنفس الإذن بيعرضوا حوار واحد', (tester) async {
    final gateway = _FakeGateway();
    final service = PermissionService(gateway: gateway);
    late BuildContext captured;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            captured = context;
            return const Scaffold(body: SizedBox());
          },
        ),
      ),
    );

    final first = askForPermission(
      captured,
      AppPermission.microphone,
      service: service,
    );
    final second = askForPermission(
      captured,
      AppPermission.microphone,
      service: service,
    );
    await tester.pumpAndSettle();

    expect(find.byType(PermissionDialog), findsOneWidget);

    // «سماح» في الحوار الوحيد بيكمّل الاتنين.
    await tester.tap(find.text('سماح'));
    await tester.pumpAndSettle();

    expect(await first, PermissionOutcome.granted);
    expect(await second, PermissionOutcome.granted);
    // الطلب الحقيقي حصل مرة واحدة.
    expect(gateway.requestCalls, 1);
    expect(find.byType(PermissionDialog), findsNothing);
  });

  testWidgets('طلب تاني بعد ما الأول خلص بيشتغل عادي', (tester) async {
    final gateway = _FakeGateway(current: PermissionState.granted);
    final service = PermissionService(gateway: gateway);
    late BuildContext captured;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            captured = context;
            return const Scaffold(body: SizedBox());
          },
        ),
      ),
    );

    expect(
      await askForPermission(captured, AppPermission.microphone,
          service: service),
      PermissionOutcome.granted,
    );
    // الإذن اتسجّل «اتسأل»، فمفيش حوار تاني.
    expect(
      await askForPermission(captured, AppPermission.microphone,
          service: service),
      PermissionOutcome.granted,
    );
    expect(gateway.statusCalls, greaterThanOrEqualTo(2));
  });

}
