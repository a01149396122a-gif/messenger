import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:messenger/data/notified_log.dart';
import 'package:messenger/data/push_payload.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// إشعارات الرسايل: رسالة واحدة = إشعار واحد، سواء الحمولة كانت
/// `data + notification` (النظام بيرسمها) أو `data-only` (التطبيق بيرسمها
/// من isolate الخلفية في `NotificationService.showFromPush`).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('data + notification وdata-only: نفس مفاتيح منع التكرار', () {
    final withNotification = RemoteMessage(
      notification: const RemoteNotification(
        title: 'رسالة جديدة',
        body: 'افتح التطبيق',
      ),
      data: <String, dynamic>{
        'type': 'new_message',
        'chat_id': 'c1',
        'seq': '7',
        'message_id': 'm1',
      },
    );
    final dataOnly = RemoteMessage(
      data: <String, dynamic>{
        'type': 'new_message',
        'chat_id': 'c1',
        'seq': '7',
        'message_id': 'm1',
      },
    );

    expect(
      PushPayload.fromData(withNotification.data).dedupeKeys,
      PushPayload.fromData(dataOnly.data).dedupeKeys,
    );
  });

  test('نفس الرسالة من مسارين: إشعار واحد بس', () async {
    final payload = PushPayload.fromData(<String, dynamic>{
      'type': 'new_message',
      'chat_id': 'c1',
      'seq': '7',
      'message_id': 'm1',
    });
    expect(await NotifiedLog.instance.claimAny(payload.dedupeKeys), isTrue);
    // المسار التاني (سواء ريل تايم أو FCM) بياخد false، فمش بيرسم حاجة.
    expect(await NotifiedLog.instance.claimAny(payload.dedupeKeys), isFalse);
  });

  test('مكالمة واردة مش رسالة جديدة', () {
    final payload = PushPayload.fromData(<String, dynamic>{
      'type': 'incoming_call',
      'call_id': 'abc',
      'chat_id': 'c1',
    });
    expect(payload.isNewMessage, isFalse);
  });

  test('المحادثة المفتوحة بتسكت، والقفل بيرجّع الإشعار', () {
    expect(
      NotificationService.suppressForActiveChat(
        isActiveChat: true,
        locked: false,
      ),
      isTrue,
    );
    expect(
      NotificationService.suppressForActiveChat(
        isActiveChat: true,
        locked: true,
      ),
      isFalse,
    );
    expect(
      NotificationService.suppressForActiveChat(
        isActiveChat: false,
        locked: false,
      ),
      isFalse,
    );
  });
}
