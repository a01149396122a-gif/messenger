import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/native_notification_bridge.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الجسر الأصلي: النداء اللي بيروح لـKotlin لازم يبقى بالشكل اللي
/// `RasayelNotificationBridge` بيقراه بالحرف، والمسار في
/// `NotificationService._show` لازم يجرّب الجسر قبل المكتبة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel bridgeChannel =
      MethodChannel(NativeNotificationBridge.channelName);
  const MethodChannel pluginChannel =
      MethodChannel('dexterous.com/flutter/local_notifications');

  final List<MethodCall> bridgeCalls = <MethodCall>[];
  final List<MethodCall> pluginCalls = <MethodCall>[];
  Object? bridgeResult = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    bridgeCalls.clear();
    pluginCalls.clear();
    bridgeResult = true;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bridgeChannel, (MethodCall call) async {
      bridgeCalls.add(call);
      return bridgeResult;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginChannel, (MethodCall call) async {
      pluginCalls.add(call);
      return call.method == 'initialize' ? true : null;
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bridgeChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginChannel, null);
  });

  test('showMessage بيبعت كل الحقول اللي الكارت محتاجها', () async {
    final NativeNotificationBridge bridge = NativeNotificationBridge();
    final DateTime at = DateTime.fromMillisecondsSinceEpoch(1700000000000);

    final bool ok = await bridge.showMessage(
      chatId: 'chat-1',
      messageId: 'msg-9',
      senderName: 'نور',
      chatTitle: 'نور',
      body: 'إزيك',
      isGroup: false,
      playSound: false,
      timestamp: at,
    );

    expect(ok, isTrue);
    final MethodCall call = bridgeCalls.single;
    expect(call.method, 'showMessageNotification');
    final Map<Object?, Object?> args = call.arguments as Map<Object?, Object?>;
    expect(args['chatId'], 'chat-1');
    expect(args['messageId'], 'msg-9');
    expect(args['senderName'], 'نور');
    expect(args['body'], 'إزيك');
    expect(args['isGroup'], isFalse);
    expect(args['playSound'], isFalse);
    expect(args['vibrate'], isTrue);
    expect(args['timestampMs'], at.millisecondsSinceEpoch);
  });

  test('نداء ناقص (بدون chatId أو messageId) مابيروحش للجسر', () async {
    final NativeNotificationBridge bridge = NativeNotificationBridge();
    expect(
        await bridge.showMessage(
            chatId: '', messageId: 'm', senderName: 'ن', body: 'ب'),
        isFalse);
    expect(
        await bridge.showMessage(
            chatId: 'c', messageId: '', senderName: 'ن', body: 'ب'),
        isFalse);
    expect(bridgeCalls, isEmpty);
  });

  test('فشل الجسر بيرجع false (المستدعي يستخدم المسار البديل)', () async {
    bridgeResult = false;
    final NativeNotificationBridge bridge = NativeNotificationBridge();
    expect(
        await bridge.showMessage(
            chatId: 'c', messageId: 'm', senderName: 'ن', body: 'ب'),
        isFalse);
  });

  test('الجسر بينده قبل المكتبة، والمكتبة مش بتتعرض', () async {
    await NotificationService.instance.init();
    pluginCalls.clear();

    final bool shown = await NotificationService.instance
        .debugShow(chatId: 'c-1', title: 'نور', body: 'إزيك');

    expect(shown, isTrue);
    expect(bridgeCalls.map((MethodCall c) => c.method),
        contains('showMessageNotification'));
    expect(pluginCalls.where((MethodCall c) => c.method == 'show'), isEmpty,
        reason: 'لو الجسر نجح مفيش إشعار تاني من المكتبة');
  });

  test('لما المكتبة تعرض، الملخّص بيتحدّث من نفس عدّاد الجسر', () async {
    // الجسر مش بيعرض الكارت (فشل)، فالمكتبة بتعرضه. بس الملخّص بتاع الجسر
    // بيعدّ من سجله، فلازم نسجّل الرسالة عنده — وإلا كان عندنا عدّادين.
    bridgeResult = false;
    await NotificationService.instance.init();
    pluginCalls.clear();
    bridgeCalls.clear();

    await NotificationService.instance
        .debugShow(chatId: 'c-3', title: 'نور', body: 'إزيك');

    expect(bridgeCalls.map((MethodCall c) => c.method),
        contains('recordMessageForSummary'),
        reason: 'الملخّص لازم يعرف بالرسالة اللي المكتبة عرضتها');
    final List<MethodCall> shows = pluginCalls
        .where((MethodCall c) => c.method == 'show')
        .toList(growable: false);
    expect(shows, hasLength(1),
        reason: 'إشعار واحد بس من المكتبة — مفيش ملخّص تاني من الدارت');
  });

  test('لو الجسر فشل بنرجع للمكتبة', () async {
    bridgeResult = false;
    await NotificationService.instance.init();
    pluginCalls.clear();

    final bool shown = await NotificationService.instance
        .debugShow(chatId: 'c-2', title: 'نور', body: 'إزيك');

    expect(shown, isTrue);
    expect(bridgeCalls.map((MethodCall c) => c.method),
        contains('showMessageNotification'));
    expect(pluginCalls.where((MethodCall c) => c.method == 'show'), isNotEmpty,
        reason: 'الـfallback لازم يعرض فعلاً');
  });
}
