import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/linked_device.dart';
import 'package:messenger/features/settings/linked_devices_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الأجهزة المرتبطة: القايمة، شارة «ده الجهاز الحالي»، وقف الإشعارات،
/// والخروج من الأجهزة التانية.
List<LinkedDevice> _devices() => <LinkedDevice>[
      LinkedDevice(
        deviceId: 'dev-this-phone',
        name: 'جهاز Android',
        platform: 'android',
        lastActiveAt: DateTime.now().subtract(const Duration(minutes: 1)),
      ),
      LinkedDevice(
        deviceId: 'dev-old-tablet',
        name: 'تابلت',
        platform: 'android',
        lastActiveAt: DateTime.now().subtract(const Duration(hours: 5)),
      ),
      const LinkedDevice(
        deviceId: 'dev-never',
        name: '',
        platform: 'web',
        lastActiveAt: null,
      ),
    ];

Future<({FakeRepository repo, List<int> signOuts})> _pump(
  WidgetTester tester, {
  List<LinkedDevice>? devices,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository()..devices = devices ?? _devices();
  final signOuts = <int>[];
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
      signOutOthers: () async => signOuts.add(1),
    ),
  ));
  await tester.pumpAndSettle();
  return (repo: repo, signOuts: signOuts);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('D8 صف «الأجهزة المرتبطة» في الإعدادات بيفتح الشاشة',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const AppUser me = AppUser(
        id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);
    final repo = FakeRepository()..devices = _devices();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: SettingsScreen(
        repository: repo,
        auth: AuthService(),
        me: me,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('الأجهزة المرتبطة'), findsOneWidget);
    await tester.tap(find.text('الأجهزة المرتبطة'));
    await tester.pumpAndSettle();
    expect(find.byType(LinkedDevicesScreen), findsOneWidget);
  });

  testWidgets('D1 القايمة بتعرض الأجهزة وآخر نشاط', (WidgetTester tester) async {
    await _pump(tester);
    expect(find.text('جهاز Android'), findsOneWidget);
    expect(find.text('تابلت'), findsOneWidget);
    // الاسم الفاضي بيتعوّض باسم المنصة مش بسطر فاضي.
    expect(find.text('جهاز Web'), findsOneWidget);
    expect(find.text('آخر نشاط: دلوقتي'), findsOneWidget);
    expect(find.text('آخر نشاط: من ٥ ساعة'), findsOneWidget);
    expect(find.text('آخر نشاط: غير معروف'), findsOneWidget);
  });

  testWidgets('D2 «ده الجهاز الحالي» على جهاز واحد بس',
      (WidgetTester tester) async {
    await _pump(tester);
    expect(find.text('ده الجهاز الحالي'), findsOneWidget);
  });

  testWidgets('D3 الجهاز الحالي مفيش عليه «وقف الإشعارات»',
      (WidgetTester tester) async {
    await _pump(tester);
    // جهازين تانيين = زرارين.
    expect(find.byTooltip('وقف الإشعارات'), findsNWidgets(2));
  });

  testWidgets('D4 «وقف الإشعارات» بينادي الريبو ويشيل الصف',
      (WidgetTester tester) async {
    final ctx = await _pump(tester);
    await tester.tap(find.byTooltip('وقف الإشعارات').first);
    await tester.pumpAndSettle();
    expect(find.text('توقف إشعارات الجهاز ده؟'), findsOneWidget);
    await tester.tap(find.text('وقف الإشعارات').last);
    await tester.pumpAndSettle();
    expect(ctx.repo.calls.any((String c) => c.startsWith('revokeDevice:')),
        isTrue);
    expect(find.text('تابلت'), findsNothing, reason: 'الصف اتشال من القايمة');
  });

  testWidgets('D5 «اخرج من الأجهزة التانية» بتأكيد وبتنفّذ',
      (WidgetTester tester) async {
    final ctx = await _pump(tester);
    await tester.tap(find.text('اخرج من الأجهزة التانية'));
    await tester.pumpAndSettle();
    expect(find.text('تخرج من الأجهزة التانية؟'), findsOneWidget);
    await tester.tap(find.text('اخرج'));
    await tester.pumpAndSettle();
    expect(ctx.signOuts, hasLength(1));
    expect(find.text('خرجت من الأجهزة التانية'), findsOneWidget);
  });

  testWidgets('D6 جهاز واحد بس = مفيش «اخرج من الأجهزة التانية»',
      (WidgetTester tester) async {
    await _pump(tester, devices: <LinkedDevice>[
      LinkedDevice(
        deviceId: 'dev-this-phone',
        name: 'جهاز Android',
        platform: 'android',
        lastActiveAt: DateTime.now(),
      ),
    ]);
    expect(find.text('اخرج من الأجهزة التانية'), findsNothing,
        reason: 'مفيش أجهزة تانية تخرج منها');
  });

  testWidgets('D7 قايمة فاضية = رسالة مش شاشة بيضا',
      (WidgetTester tester) async {
    await _pump(tester, devices: const <LinkedDevice>[]);
    expect(find.text('مفيش أجهزة مسجّلة'), findsOneWidget);
  });
}
