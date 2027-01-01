import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/native_notification_bridge.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// مسار «التطبيق مقفول تمامًا»: الإشعار بيوصل من الـisolate الخلفي بتاع FCM
/// (`showFromPush`) — لازم يوصل للجسر الأصلي، وميتعلّقش بحالة
/// flutter_local_notifications.
///
/// العيب اللي الاختبارات دي بتحرسه: `_show` كانت بتبدأ بـ
/// `if (!_pluginReady) return false;` **قبل** اختيار الباك-إند. في الـisolate
/// الخلفي، لو المكتبة ماقدرتش تتهيّأ، الإشعار كان بيضيع والجسر مااتناداش
/// أصلًا — يعني الشرط الأساسي (إشعار والتطبيق مقفول) كان بيتكسر في المسار
/// اللي اتبني مخصوص للحالة دي.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel bridgeChannel =
      MethodChannel(NativeNotificationBridge.channelName);
  const MethodChannel pluginChannel =
      MethodChannel('dexterous.com/flutter/local_notifications');

  final List<MethodCall> bridgeCalls = <MethodCall>[];
  final List<MethodCall> pluginCalls = <MethodCall>[];
  String backend = 'native';

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      // المستخدم محفوظ من آخر فتحة للتطبيق: من غيره الدوس على الإشعار
      // مابيفتحش المحادثة (Kotlin بيطلب ownerId).
      'notif_uid_v1': 'user-1',
    });
    bridgeCalls.clear();
    pluginCalls.clear();
    backend = 'native';
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bridgeChannel, (MethodCall call) async {
      bridgeCalls.add(call);
      switch (call.method) {
        case 'getNotificationBackend':
          return backend;
        case 'hasNotificationBackendChoice':
          return true;
        case 'showMessageNotification':
          return <String, Object?>{'status': 'posted'};
        case 'claimNotification':
          return <String, Object?>{'status': 'acquired', 'claimToken': 't-1'};
        default:
          return true;
      }
    });
    // الـisolate الخلفي: المكتبة مابتهيّأش (مفيش Activity). ده اللي كان
    // بيوقف الإشعار قبل ما الجسر يتنادى.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginChannel, (MethodCall call) async {
      pluginCalls.add(call);
      if (call.method == 'initialize') {
        throw PlatformException(
          code: 'no_activity',
          message: 'background isolate has no activity',
        );
      }
      return null;
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bridgeChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginChannel, null);
  });

  List<MethodCall> bridgeShows() => bridgeCalls
      .where((MethodCall c) => c.method == 'showMessageNotification')
      .toList(growable: false);

  List<MethodCall> pluginShows() =>
      pluginCalls.where((MethodCall c) => c.method == 'show').toList(growable: false);

  test('التطبيق مقفول + المكتبة مش جاهزة: الإشعار بيتعرض من الجسر', () async {
    await NotificationService.instance.showFromPush(<String, dynamic>{
      'type': 'new_message',
      'chat_id': 'chat-9',
      'message_id': 'msg-9',
      'seq': '12',
      'sender_name': 'نور',
      'chat_title': 'نور',
      'body': 'إزيك',
      'is_group': '0',
    });

    expect(bridgeShows(), hasLength(1),
        reason: 'المسار الأصلي هو اللي بيعرض، مش المكتبة');
    final Map<Object?, Object?> args =
        bridgeShows().single.arguments as Map<Object?, Object?>;
    expect(args['chatId'], 'chat-9');
    expect(args['messageId'], 'msg-9');
    expect(args['senderName'], 'نور');
    expect(args['body'], 'إزيك');
    expect(args['ownerId'], 'user-1',
        reason: 'من غيره الدوس على الإشعار مابيفتحش المحادثة');
    expect(pluginShows(), isEmpty, reason: 'إشعار واحد بس: مفيش نسخة من المكتبة');
  });

  test('التطبيق مقفول + الراية legacy: مفيش عرض وهمي', () async {
    backend = 'legacy';

    await NotificationService.instance.showFromPush(<String, dynamic>{
      'type': 'new_message',
      'chat_id': 'chat-10',
      'message_id': 'msg-10',
      'seq': '13',
      'sender_name': 'نور',
      'body': 'رسالة تانية',
    });

    expect(bridgeShows(), isEmpty);
    expect(pluginShows(), isEmpty,
        reason: 'المكتبة مش جاهزة: لازم ترجّع فشل، مش تقول إنها عرضت');
  });

  test('رسالة واحدة من مسارين (ريل تايم + FCM): إشعار واحد', () async {
    backend = 'native';
    await NotificationService.instance.showFromPush(<String, dynamic>{
      'type': 'new_message',
      'chat_id': 'chat-11',
      'message_id': 'msg-11',
      'seq': '14',
      'sender_name': 'نور',
      'body': 'مكررة',
    });
    await NotificationService.instance.showFromPush(<String, dynamic>{
      'type': 'new_message',
      'chat_id': 'chat-11',
      'message_id': 'msg-11',
      'seq': '14',
      'sender_name': 'نور',
      'body': 'مكررة',
    });

    expect(bridgeShows(), hasLength(1),
        reason: 'الحجز المشترك بيمنع الإشعار التاني قبل ما يوصل للجسر');
  });
}
