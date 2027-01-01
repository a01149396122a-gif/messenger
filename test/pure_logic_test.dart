import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/data/outbox.dart';

void main() {
  group('تطبيع أرقام الموبايل', () {
    test('نفس الرقم بكل الصيغ المصرية يطلع نفس النتيجة', () {
      const expected = '+201012345678';
      expect(ContactMatchService.normalizeE164('01012345678'), expected);
      expect(ContactMatchService.normalizeE164('1012345678'), expected);
      expect(ContactMatchService.normalizeE164('+201012345678'), expected);
      expect(ContactMatchService.normalizeE164('00201012345678'), expected);
      expect(ContactMatchService.normalizeE164('0101 234 5678'), expected);
      expect(ContactMatchService.normalizeE164('010-1234-5678'), expected);
    });

    test('البصمة ثابتة لنفس الرقم ومختلفة لأرقام مختلفة', () {
      final a = ContactMatchService.hashPhone('01012345678');
      final b = ContactMatchService.hashPhone('+201012345678');
      final c = ContactMatchService.hashPhone('01012345679');
      expect(a, isNotNull);
      expect(a, b);
      expect(a, isNot(c));
      expect(a!.length, 64);
    });

    test('الأرقام الغلط بترجع null مش بصمة غلط', () {
      expect(ContactMatchService.normalizeE164(''), isNull);
      expect(ContactMatchService.normalizeE164('12'), isNull);
      expect(ContactMatchService.normalizeE164('كلام مش رقم'), isNull);
    });
  });

  group('طابور الرسايل', () {
    test('التحويل لـ JSON وبالعكس بيحفظ كل الحقول', () {
      final item = OutboxItem(
        clientMsgId: 'c1',
        chatId: 'chat-1',
        text: 'رسالة',
        createdAt: DateTime(2026, 12, 20, 10),
        replyTo: 'm0',
        metadata: const {'path': 'a/b/c.webp'},
      );
      final back = OutboxItem.fromJson(item.toJson())!;
      expect(back.clientMsgId, 'c1');
      expect(back.chatId, 'chat-1');
      expect(back.text, 'رسالة');
      expect(back.replyTo, 'm0');
      expect(back.kind, 'send');
      expect(back.metadata?['path'], 'a/b/c.webp');
    });

    test('عنصر تعديل بيحفظ نوعه ورقم الرسالة', () {
      final item = OutboxItem(
        clientMsgId: 'e1',
        chatId: 'chat-1',
        text: 'معدّل',
        createdAt: DateTime(2026, 12, 20, 11),
        kind: 'edit',
        messageId: 'm1',
      );
      final back = OutboxItem.fromJson(item.toJson())!;
      expect(back.kind, 'edit');
      expect(back.messageId, 'm1');
    });

    test('صف ناقص بيرجع null بدل ما يقع', () {
      expect(OutboxItem.fromJson(const {'chat_id': 'x'}), isNull);
      expect(OutboxItem.fromJson(const {'client_msg_id': 'x'}), isNull);
    });
  });
}
