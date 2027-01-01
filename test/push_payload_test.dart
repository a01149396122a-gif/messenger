import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/notified_log.dart';
import 'package:messenger/data/push_payload.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('بيانات إشعار البوش', () {
    test('المفاتيح الجديدة: conversation_id و message_id و sender_id', () {
      final payload = PushPayload.fromData(<String, dynamic>{
        'type': 'new_message',
        'message_id': 'm-1',
        'conversation_id': 'c-1',
        'sender_id': 'u-1',
      });

      expect(payload.isNewMessage, isTrue);
      expect(payload.conversationId, 'c-1');
      expect(payload.messageId, 'm-1');
      expect(payload.senderId, 'u-1');
      expect(payload.seq, isNull);
      expect(payload.dedupeKeys, <String>['msg:m-1']);
    });

    test('المفاتيح القديمة لسه شغالة: chat_id و seq', () {
      final payload = PushPayload.fromData(<String, dynamic>{
        'chat_id': 'c-2',
        'seq': '17',
        'sender_id': 'u-2',
      });

      expect(payload.conversationId, 'c-2');
      expect(payload.seq, 17);
      expect(payload.dedupeKeys, <String>['c-2:17']);
    });

    test('لو الاتنين موجودين، بنحجز المفتاحين عشان منعملش إشعارين', () {
      final payload = PushPayload.fromData(<String, dynamic>{
        'conversation_id': 'c-3',
        'chat_id': 'c-3',
        'message_id': 'm-3',
        'seq': 9,
      });

      expect(payload.dedupeKeys, <String>['msg:m-3', 'c-3:9']);
    });

    test('قيم فاضية أو مسافات مش بتتحول لمفاتيح', () {
      final payload = PushPayload.fromData(<String, dynamic>{
        'conversation_id': '   ',
        'message_id': '',
        'seq': null,
      });

      expect(payload.conversationId, isNull);
      expect(payload.messageId, isNull);
      expect(payload.dedupeKeys, isEmpty);
    });

    test('نوع مش رسالة جديدة (تعديل/حذف) مش إشعار', () {
      expect(
        PushPayload.fromData(<String, dynamic>{'type': 'message_edited'})
            .isNewMessage,
        isFalse,
      );
      expect(
        PushPayload.fromData(<String, dynamic>{'type': 'new_message'})
            .isNewMessage,
        isTrue,
      );
      // مفيش نوع خالص = رسالة جديدة (توافق مع السيرفر القديم)
      expect(
        PushPayload.fromData(<String, dynamic>{'chat_id': 'c'}).isNewMessage,
        isTrue,
      );
    });
  });

  group('حجز مفاتيح الإشعار بين المسارين', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await NotifiedLog.instance.clear();
    });

    test('مسار FCM حجز مفتاح الرسالة بيمنع مسار الريل تايم من نفس الرسالة',
        () async {
      expect(
        await NotifiedLog.instance
            .claimAny(PushPayload.fromData(<String, dynamic>{
          'message_id': 'm-9',
        }).dedupeKeys),
        isTrue,
      );
      expect(
        await NotifiedLog.instance
            .claimAny(PushPayload.fromData(<String, dynamic>{
          'conversation_id': 'c-9',
          'message_id': 'm-9',
          'seq': 3,
        }).dedupeKeys),
        isFalse,
      );
    });

    test('لو الـ message_id اتأخر، مفتاح محادثة+seq بيمنع التكرار', () async {
      expect(
        await NotifiedLog.instance
            .claim(NotifiedLog.keyFor(chatId: 'c', seq: 4)),
        isTrue,
      );
      expect(
        await NotifiedLog.instance.claimAny(<String>['msg:m-4', 'c:4']),
        isFalse,
      );
    });

    test('releaseAll بيرجّع المفاتيح كلها', () async {
      const keys = <String>['msg:m-5', 'c:5'];
      expect(await NotifiedLog.instance.claimAny(keys), isTrue);
      await NotifiedLog.instance.releaseAll(keys);
      expect(await NotifiedLog.instance.claimAny(keys), isTrue);
    });
  });
}
