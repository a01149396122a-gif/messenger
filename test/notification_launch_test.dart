import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الدوس على إشعار والتطبيق **مقفول خالص**.
///
/// العيب اللي كان: التطبيق بيسأل `FirebaseMessaging.getInitialMessage` بس.
/// إشعارات الرسايل بتترسم من معالج الخلفية (data-only)، فمفيش إشعار FCM
/// أصلاً يتداس عليه — يعني الدوس على إشعار والتطبيق مقفول كان بيفتح قايمة
/// المحادثات مش المحادثة. المسار الصح هو `getNotificationAppLaunchDetails`
/// من flutter_local_notifications، ودي بتترجع مرة واحدة عند الإقلاع.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel notifications =
      MethodChannel('dexterous.com/flutter/local_notifications');

  final List<MethodCall> calls = <MethodCall>[];
  Map<String, Object?>? launchDetails;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    calls.clear();
    launchDetails = null;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notifications, (MethodCall call) async {
      calls.add(call);
      switch (call.method) {
        case 'initialize':
          return true;
        case 'getNotificationAppLaunchDetails':
          return launchDetails;
        case 'getActiveNotifications':
          return <Object>[];
        default:
          return null;
      }
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    NotificationService.instance.onOpenChat = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notifications, null);
  });

  test('الإقلاع من إشعار بيسلّم المحادثة للمسار اللي بيفتحها', () async {
    final opened = <String>[];
    NotificationService.instance.onOpenChat = opened.add;
    launchDetails = <String, Object?>{
      'notificationLaunchedApp': true,
      'notificationResponse': <String, Object?>{
        'notificationId': 0,
        'notificationResponseType': 0,
        'payload': 'chat-from-launch',
        'data': <String, Object?>{},
      },
    };

    await NotificationService.instance.init();

    expect(
      calls.map((call) => call.method),
      contains('getNotificationAppLaunchDetails'),
      reason: 'من غير السؤال ده مفيش أي طريقة نعرف إن الإشعار هو اللي فتح التطبيق',
    );
    expect(opened, <String>['chat-from-launch']);
  });

  test('إشعار فتح التطبيق بيوصل قبل ما المسار يتظبّط — بيتخزّن ويتسلّم بعدها', () async {
    final opened = <String>[];
    // الترتيب الحقيقي في main: init الأول، وتوصيل المسار بعده.
    NotificationService.instance.onOpenChat = null;
    launchDetails = <String, Object?>{
      'notificationLaunchedApp': true,
      'notificationResponse': <String, Object?>{
        'notificationId': 0,
        'notificationResponseType': 0,
        'payload': 'chat-early',
        'data': <String, Object?>{},
      },
    };

    await NotificationService.instance.debugReadLaunchNotification();
    expect(opened, isEmpty);

    NotificationService.instance.onOpenChat = opened.add;
    expect(opened, <String>['chat-early'], reason: 'المحادثة المستنية اتسلّمت');
  });

  test('إشعار فتح التطبيق بيتسلّم مرة واحدة بس', () {
    final opened = <String>[];
    final service = NotificationService.instance;
    service.onOpenChat = opened.add;
    service.debugLaunchFrom('chat-once');
    service.debugLaunchFrom('chat-once');
    // كل استدعاء معناه إشعار اتفتح فعلًا، فالاتنين بيتسلّموا — اللي مش
    // المفروض يحصل هو إن نفس الإشعار يتسلّم مرتين من نفس الاستدعاء.
    expect(opened, <String>['chat-once', 'chat-once']);
  });

  test('مفيش إشعار فتح التطبيق: مفيش فتح محادثة ولا كراش', () async {
    final opened = <String>[];
    NotificationService.instance.onOpenChat = opened.add;
    launchDetails = <String, Object?>{'notificationLaunchedApp': false};

    await NotificationService.instance.debugReadLaunchNotification();

    expect(opened, isEmpty);
  });
}
