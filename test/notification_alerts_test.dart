import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/notification_alerts.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «شكل كل نوع»: لكل نوع إشعار شكل مستقل (صوت واهتزاز / صامت / باهت)،
/// بيتحفظ، وبيحكم على العرض الحقيقي — مش صف ديكور.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel pluginChannel =
      MethodChannel('dexterous.com/flutter/local_notifications');
  const MethodChannel bridgeChannel =
      MethodChannel('rasayel/native_bridge');
  const MethodChannel permissions = MethodChannel('messenger/permissions');

  final List<MethodCall> pluginCalls = <MethodCall>[];
  final List<MethodCall> bridgeCalls = <MethodCall>[];
  Object? bridgeResult = false;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    NotificationAlertStore.instance.reset();
    pluginCalls.clear();
    bridgeCalls.clear();
    bridgeResult = false;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginChannel, (MethodCall call) async {
      pluginCalls.add(call);
      return call.method == 'initialize' ? true : null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bridgeChannel, (MethodCall call) async {
      bridgeCalls.add(call);
      return bridgeResult;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, (MethodCall call) async {
      return 'granted';
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bridgeChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, null);
  });

  test('الافتراضي «صوت واهتزاز» لكل نوع', () {
    for (final NotificationKind kind in NotificationKind.values) {
      expect(NotificationAlertStore.instance.valueOf(kind),
          NotificationAlert.loud,
          reason: '${kind.name} لازم يبدأ زي سلوك التطبيق القديم');
    }
  });

  test('الاختيار بيتحفظ وبيترجع بعد إعادة التشغيل', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.call, NotificationAlert.silent);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(NotificationAlertStore.keyFor(NotificationKind.call)),
        'silent');

    NotificationAlertStore.instance.reset();
    expect(NotificationAlertStore.instance.valueOf(NotificationKind.call),
        NotificationAlert.loud);
    await NotificationAlertStore.instance.load();
    expect(NotificationAlertStore.instance.valueOf(NotificationKind.call),
        NotificationAlert.silent,
        reason: 'التحميل عند بدء التطبيق لازم يرجّع اختيار المستخدم');
  });

  test('«باهت» بيروح لقناة منخفضة الأهمية، و«صامت» لقناة صامتة', () {
    expect(NotificationAlert.loud.androidChannel, isNull,
        reason: 'الصوت والاهتزاز بيتحددوا من إعدادات النغمة/الاهتزاز');
    expect(NotificationAlert.silent.androidChannel, 'messages_silent_v1');
    expect(NotificationAlert.faded.androidChannel, 'messages_quiet_v1');
  });

  testWidgets('الشاشة بتعرض الأربع أنواع وبتغيّر الشكل', (tester) async {
    tester.view.physicalSize = const Size(412, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext c, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const NotificationsSettingsScreen(),
    ));
    await tester.pumpAndSettle();

    for (final String label in <String>['الرسايل', 'المجموعات', 'المكالمات', 'الحالات']) {
      expect(find.text(label), findsWidgets, reason: 'صف «$label» لازم يبان');
    }

    await tester.tap(find.text('المكالمات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('صامت'));
    await tester.pumpAndSettle();

    expect(NotificationAlertStore.instance.valueOf(NotificationKind.call),
        NotificationAlert.silent,
        reason: 'الاختيار من نفس الشاشة لازم يوصل للـstore');
  });

  test('«صامت» على المجموعات بيمنع الصوت فعلًا في العرض الحقيقي', () async {
    await NotificationService.instance.init();
    await NotificationAlertStore.instance
        .set(NotificationKind.group, NotificationAlert.silent);
    await NotificationAlertStore.instance
        .set(NotificationKind.message, NotificationAlert.loud);
    pluginCalls.clear();

    // مسار المكتبة (الجسر بيرجع false في الاختبار ده).
    await NotificationService.instance.debugShow(
      chatId: 'g-1',
      title: 'فريق الشغل · نور',
      body: 'إزيك',
      isGroup: true,
    );

    final MethodCall show =
        pluginCalls.firstWhere((MethodCall c) => c.method == 'show');
    final String args = '${show.arguments}';
    expect(args, contains('messages_silent_v1'),
        reason: 'المجموعة «صامتة» لازم تروح لقناة صامتة');
  });

  test('المعاينة بتستخدم نفس شكل التنبيه', () async {
    await NotificationService.instance.init();
    await NotificationAlertStore.instance
        .set(NotificationKind.group, NotificationAlert.silent);
    pluginCalls.clear();

    await NotificationService.instance.previewAlert(NotificationKind.group);

    final MethodCall show =
        pluginCalls.firstWhere((MethodCall c) => c.method == 'show');
    final Map<Object?, Object?> details =
        (show.arguments as Map<Object?, Object?>);
    final Map<Object?, Object?> android =
        (details['platformSpecifics'] as Map<Object?, Object?>?) ??
            (details['android'] as Map<Object?, Object?>? ?? <Object?, Object?>{});
    expect('${details.toString()}', contains('messages_silent_v1'),
        reason: 'المعاينة لازم تستخدم قناة «صامت»');
    expect(android, isNotNull);
  });
}
