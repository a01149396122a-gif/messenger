// test-quality: منطق بحت على قايمة عناصر الطابور — مفيش واجهة ولا حدث، بيقيس
// قرار «إيه اللي يتشال» بس.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/features/chat/permanent_rejection_scope.dart';

OutboxItem _item(
  String id,
  String chatId, {
  String? permanent,
  bool failed = false,
}) =>
    OutboxItem(
      clientMsgId: id,
      chatId: chatId,
      text: 'x',
      createdAt: DateTime(2027, 1, 1),
      failed: failed,
      permanentError: permanent,
    );

void main() {
  group('نطاق شيل الرفض الدائم', () {
    test('نجاح إرسال في شات (ب) مش بيشيل رفض شات (أ)', () {
      final items = <OutboxItem>[
        _item('a1', 'chat-a', permanent: 'مش عضو في المجموعة'),
        _item('b1', 'chat-b'),
      ];
      // إرسال نجح في (ب): مفيش حاجة تتشال.
      expect(stalePermanentRejectionIds(chatId: 'chat-b', items: items),
          isEmpty);
      // رفض (أ) لسه مكانه — يتشال بس لما إرسال ينجح في (أ).
      expect(stalePermanentRejectionIds(chatId: 'chat-a', items: items),
          <String>['a1']);
    });

    test('إرسال ناجح في نفس الشات بيشيل رفضه هو بس', () {
      final items = <OutboxItem>[
        _item('a1', 'chat-a', permanent: 'الحساب موقوف'),
        _item('a2', 'chat-a'),
        _item('b1', 'chat-b', permanent: 'مش عضو'),
      ];
      expect(stalePermanentRejectionIds(chatId: 'chat-a', items: items),
          <String>['a1']);
    });

    test('الفشل العادي (لسه بيتحاول) مش رفض دائم — ما بيتشالش', () {
      final items = <OutboxItem>[
        _item('a1', 'chat-a', failed: true),
      ];
      expect(stalePermanentRejectionIds(chatId: 'chat-a', items: items),
          isEmpty);
    });

    test('شات مفيهوش عناصر بيرجّع فاضي', () {
      expect(
        stalePermanentRejectionIds(chatId: 'chat-x', items: <OutboxItem>[]),
        isEmpty,
      );
    });
  });
}
