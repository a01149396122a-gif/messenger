import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/data/push_health.dart';
import 'package:messenger/features/settings/notifications_troubleshoot_screen.dart';
import 'package:messenger/features/settings/settings_kit.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// قسم «فحص المسار» في شاشة «الإشعارات مش بتوصل».
///
/// الشرط اللي بيتفرض هنا: الحالة المعروضة حقيقية. الطبقة اللي مالهاش دليل
/// بتتعرض «مش مقاس» — مش «تمام». أي محاولة تخلي الشاشة تطمّن المستخدم من
/// غير قياس بتحمّر التست ده.
class _FakeGateway implements PermissionGateway {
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
  Future<DeviceVendor> deviceVendor() async => const DeviceVendor(
        manufacturer: 'Samsung',
        brand: 'samsung',
        sdkInt: 34,
      );

  @override
  Future<bool?> isIgnoringBatteryOptimizations() async => true;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

Widget _app({
  required PushObservations observations,
  required void Function() onRead,
}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: NotificationsTroubleshootScreen(
        service: PermissionService(gateway: _FakeGateway()),
        observations: () async {
          onRead();
          return observations;
        },
      ),
    ),
  );
}

/// قسم الفحص في آخر الشاشة: بننزل له قبل أي فحص (ListView بيبني اللي
/// بيبان بس).
Future<void> _toHealth(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('فحص المسار'),
    240,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

/// سطر الطبقة: القيمة اللي جوه نفس الصف اللي عنوانه [title].
Finder _valueOf(String title, String value) => find.byWidgetPredicate(
      (Widget w) =>
          w is SettingsKitTile && w.title == title && w.value == value,
      description: 'صف «$title» بقيمة «$value»',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('الطبقات الخمسة ظاهرة بأسمائها المختصرة', (tester) async {
    await tester.pumpWidget(
      _app(observations: const PushObservations(), onRead: () {}),
    );
    await tester.pumpAndSettle();
    await _toHealth(tester);

    expect(find.text('فحص المسار'), findsOneWidget);
    for (final PushHealthLayer layer in PushHealthLayer.values) {
      expect(find.text(layer.label), findsOneWidget, reason: layer.name);
    }
  });

  testWidgets('مفيش دليل: الطبقات بتقول «مش مقاس» مش «تمام»', (tester) async {
    await tester.pumpWidget(
      _app(
        // ولا طبقة قابلة للقراءة: مفيش توكن مقروء ولا حدث حصل.
        observations: const PushObservations(tokenReadable: false),
        onRead: () {},
      ),
    );
    await tester.pumpAndSettle();
    await _toHealth(tester);

    // التوكن: مش قادرين نقراه في التست، والباقي مفيش عليه حدث.
    expect(_valueOf('التوكن', 'مش مقاس'), findsOneWidget);
    expect(_valueOf('الخلفية', 'مش مقاس'), findsOneWidget);
    expect(_valueOf('الفتح', 'مش مقاس'), findsOneWidget);
    expect(_valueOf('الرد', 'مش مقاس'), findsOneWidget);
    expect(find.text('تمام'), findsNothing);
  });

  testWidgets('كل طبقة واقعة بتتعرض «مشكلة» بسببها', (tester) async {
    await tester.pumpWidget(
      _app(
        observations: const PushObservations(
          token: 'tok',
          permissionGranted: true,
          lastOpenReached: false,
          lastReplyOk: false,
        ),
        onRead: () {},
      ),
    );
    await tester.pumpAndSettle();
    await _toHealth(tester);

    expect(_valueOf('التوكن', 'مشكلة'), findsOneWidget);
    expect(find.text('مش متسجل على السيرفر'), findsOneWidget);
    expect(_valueOf('الفتح', 'مشكلة'), findsOneWidget);
    expect(_valueOf('الرد', 'مشكلة'), findsOneWidget);
    // البانر سليم لأن الإذن ممنوح والشانل مش مقفول.
    expect(_valueOf('البانر', 'تمام'), findsOneWidget);
  });

  testWidgets('كل طبقة شغالة: «تمام» بالوقت الحقيقي', (tester) async {
    await tester.pumpWidget(
      _app(
        observations: PushObservations(
          token: 'tok',
          tokenSavedAt: DateTime(2026, 12, 31, 9, 15),
          backgroundRunAt: DateTime(2026, 12, 31, 9, 20),
          permissionGranted: true,
          lastOpenReached: true,
          lastReplyOk: true,
        ),
        onRead: () {},
      ),
    );
    await tester.pumpAndSettle();
    await _toHealth(tester);

    expect(_valueOf('التوكن', 'تمام'), findsOneWidget);
    expect(find.textContaining('٩:١٥ ص'), findsOneWidget);
    expect(_valueOf('الخلفية', 'تمام'), findsOneWidget);
    expect(_valueOf('البانر', 'تمام'), findsOneWidget);
    expect(_valueOf('الفتح', 'تمام'), findsOneWidget);
    expect(_valueOf('الرد', 'تمام'), findsOneWidget);
    expect(find.text('مشكلة'), findsNothing);
  });

  testWidgets('«تحديث» بيعيد القراءة من جديد', (tester) async {
    var reads = 0;
    await tester.pumpWidget(
      _app(
        observations: const PushObservations(),
        onRead: () => reads++,
      ),
    );
    await tester.pumpAndSettle();
    await _toHealth(tester);
    expect(reads, 1);

    await tester.tap(find.text('تحديث'));
    await tester.pumpAndSettle();
    expect(reads, 2);
  });

  testWidgets('عرض ٣٦٠dp: مفيش overflow في قسم الفحص', (tester) async {
    // عرض موبايل عبدالله (360dp). القيم بتظهر جنب العنوان، وأطول تفصيل
    // («متسجل — آخر تحديث أمس ٦:٢٠ م») هو اللي بيكسر السطر لو المساحة ضيقة.
    tester.view.physicalSize = const Size(360 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        observations: PushObservations(
          token: 'tok',
          tokenSavedAt: DateTime.now().subtract(const Duration(days: 1)),
          backgroundRunAt: DateTime.now(),
          permissionGranted: true,
          lastOpenReached: false,
          lastReplyOk: false,
        ),
        onRead: () {},
      ),
    );
    await tester.pumpAndSettle();
    await _toHealth(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('فحص المسار'), findsOneWidget);
  });

  testWidgets('السطر اللي بيشرح معنى «مش مقاس» موجود', (tester) async {
    await tester.pumpWidget(
      _app(observations: const PushObservations(), onRead: () {}),
    );
    await tester.pumpAndSettle();
    await _toHealth(tester);

    expect(
      find.textContaining('(مش مقاس)'),
      findsOneWidget,
      reason: 'من غير السطر ده «مش مقاس» تبان عطل للمستخدم',
    );
  });
}
