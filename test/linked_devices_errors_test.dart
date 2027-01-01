import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/linked_devices_failure.dart';
import 'package:messenger/domain/models/linked_device.dart';
import 'package:messenger/features/settings/linked_devices_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الأجهزة المرتبطة: الفشل مش «مفيش أجهزة».
///
/// العيب اللي كان: `listDevices()` بتبلع أي استثناء وترجّع قايمة فاضية،
/// فالشاشة تقول «مفيش أجهزة مسجّلة» لما السيرفر يرفض — تأكيد كاذب.
Future<FakeRepository> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final FakeRepository repo = FakeRepository();
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: LinkedDevicesScreen(
      repository: repo,
      currentDeviceId: () async => 'dev-this-phone',
      signOutOthers: () async {},
    ),
  ));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('السيرفر رفض: حالة خطأ صريحة، مش «مفيش أجهزة مسجّلة»',
      (tester) async {
    final FakeRepository repo = await _pump(tester);
    repo.devicesFailure = const LinkedDevicesUnavailable(
      LinkedDevicesFailureReason.rpcMissing,
    );
    // إعادة تحميل بالحالة الجديدة (زي ما المستخدم بيدوس تحديث).
    await tester.tap(find.byTooltip('تحديث'));
    await tester.pumpAndSettle();

    expect(find.text('مش قادر أجيب الأجهزة'), findsOneWidget);
    expect(find.textContaining('محتاجة تحديث قاعدة البيانات'), findsOneWidget,
        reason: 'السبب مكتوب للمستخدم مش مخفي');
    expect(find.text('حاول تاني'), findsOneWidget);
    expect(find.text('مفيش أجهزة مسجّلة'), findsNothing,
        reason: 'ده كان التأكيد الكاذب');
  });

  testWidgets('«حاول تاني» بينجح بعد فشل: القايمة بترجع تظهر', (tester) async {
    final FakeRepository repo = await _pump(tester);
    repo.devicesFailure = const LinkedDevicesUnavailable(
      LinkedDevicesFailureReason.network,
    );
    await tester.tap(find.byTooltip('تحديث'));
    await tester.pumpAndSettle();
    expect(find.text('مش قادر أجيب الأجهزة'), findsOneWidget);

    // الشبكة رجعت، والأجهزة موجودة.
    repo.devicesFailure = null;
    repo.devices = <LinkedDevice>[
      LinkedDevice(
        deviceId: 'dev-this-phone',
        name: 'جهاز Android',
        platform: 'android',
        lastActiveAt: DateTime.now(),
      ),
      LinkedDevice(
        deviceId: 'dev-old-tablet',
        name: 'تابلت',
        platform: 'android',
        lastActiveAt: DateTime.now().subtract(const Duration(hours: 5)),
      ),
    ];
    await tester.tap(find.text('حاول تاني'));
    await tester.pumpAndSettle();

    expect(find.text('مش قادر أجيب الأجهزة'), findsNothing);
    expect(find.text('جهاز Android'), findsOneWidget);
    expect(find.text('تابلت'), findsOneWidget);
    expect(find.text('ده الجهاز الحالي'), findsOneWidget);
  });

  testWidgets('نجاح بقايمة فاضية: «مفيش أجهزة مسجّلة» هي الصح هنا',
      (tester) async {
    final FakeRepository repo = await _pump(tester);
    repo.devices = <LinkedDevice>[];
    await tester.tap(find.byTooltip('تحديث'));
    await tester.pumpAndSettle();

    expect(find.text('مفيش أجهزة مسجّلة'), findsOneWidget);
    expect(find.text('مش قادر أجيب الأجهزة'), findsNothing);
  });

  test('سبب الفشل بيتحدد من نص الاستثناء', () {
    expect(
      linkedDevicesReasonOf(Exception('PostgrestException: 42883')),
      LinkedDevicesFailureReason.rpcMissing,
    );
    expect(
      linkedDevicesReasonOf(Exception('SocketException: Failed host lookup')),
      LinkedDevicesFailureReason.network,
    );
    expect(
      linkedDevicesReasonOf(Exception('PostgrestException: 401 Unauthorized')),
      LinkedDevicesFailureReason.denied,
    );
    expect(
      linkedDevicesReasonOf(Exception('حاجة غريبة')),
      LinkedDevicesFailureReason.unknown,
    );
  });
}
