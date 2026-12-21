import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/push_service.dart';

/// معالج الخلفية لازم يرسم الإشعار بنفسه في حالة واحدة بس: لما الرسالة تيجي
/// **data-only** (مفيش `notification` في الحمولة) — لأن أندرويد مش بيرسم حاجة
/// في الحالة دي.
///
/// لو الحمولة فيها `notification`، النظام بيرسمها، ولو التطبيق رسم كمان
/// يبقى عندنا إشعارين لنفس الرسالة.
void main() {
  test('data + notification: النظام بيرسمها، مفيش إشعار تاني', () {
    final message = RemoteMessage(
      notification: const RemoteNotification(
        title: 'رسالة جديدة',
        body: 'افتح التطبيق',
      ),
      data: <String, dynamic>{
        'type': 'new_message',
        'chat_id': 'c1',
        'seq': '7',
      },
    );
    expect(backgroundNeedsLocalNotification(message), isFalse);
  });

  test('data-only: التطبيق لازم يرسم إشعار واحد', () {
    final message = RemoteMessage(
      data: <String, dynamic>{
        'type': 'new_message',
        'chat_id': 'c1',
        'seq': '7',
        'sender_name': 'أحمد',
        'body': 'إزيك',
      },
    );
    expect(backgroundNeedsLocalNotification(message), isTrue);
  });

  test('مكالمة واردة: مسارها واجهة المكالمة مش إشعار رسالة', () {
    final message = RemoteMessage(
      data: <String, dynamic>{
        'type': 'incoming_call',
        'call_id': 'abc',
        'chat_id': 'c1',
      },
    );
    expect(backgroundNeedsLocalNotification(message), isFalse);
  });

  test('تعديل أو حذف رسالة: مفيش إشعار', () {
    final message = RemoteMessage(
      data: <String, dynamic>{
        'type': 'message_update',
        'chat_id': 'c1',
        'seq': '7',
      },
    );
    expect(backgroundNeedsLocalNotification(message), isFalse);
  });
}
