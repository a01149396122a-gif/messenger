import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/native_notification_bridge.dart';

/// الجسر الأصلي: النداء اللي بيروح لـKotlin لازم يبقى بالشكل اللي
/// `RasayelNotificationBridge.showMessageNotification` بيقراه بالحرف.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel =
      MethodChannel(NativeNotificationBridge.channelName);
  final List<MethodCall> calls = <MethodCall>[];
  Object? reply = true;

  setUp(() {
    calls.clear();
    reply = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return reply;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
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
    expect(calls, hasLength(1));
    final MethodCall call = calls.single;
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

  test('نداء ناقص (بدون chatId أو messageId) مابيروحش للسيرفر', () async {
    final NativeNotificationBridge bridge = NativeNotificationBridge();
    expect(
        await bridge.showMessage(
            chatId: '', messageId: 'm', senderName: 'ن', body: 'ب'),
        isFalse);
    expect(
        await bridge.showMessage(
            chatId: 'c', messageId: '', senderName: 'ن', body: 'ب'),
        isFalse);
    expect(calls, isEmpty);
  });

  test('فشل الجسر بيرجع false (المستدعي يستخدم المسار البديل)', () async {
    reply = false;
    final NativeNotificationBridge bridge = NativeNotificationBridge();
    expect(
        await bridge.showMessage(
            chatId: 'c', messageId: 'm', senderName: 'ن', body: 'ب'),
        isFalse);
  });
}
