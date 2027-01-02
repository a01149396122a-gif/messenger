// test-quality: بيانات: علامات ✓/✓✓ مشتقة من chat_list (last_sender_id/last_read_seq) — مفيش فعل واجهة هنا
// سبب الملف: عبدالله شاف إن قايمة المحادثات مافهاش علامات ✓/✓✓، فمضطر
// يفتح كل شات عشان يعرف رسالته وصلت ولا اتقريت.
//
// البيانات كلها موجودة في `chat_list` من غير أي عمود جديد، والقاعدة:
// العلامة تظهر **بس** لو آخر رسالة منّي (زي واتساب).
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';

ChatMemberInfo member(String id, int lastReadSeq) => ChatMemberInfo(
      userId: id,
      role: ChatRole.member,
      username: id,
      displayName: id,
      lastReadSeq: lastReadSeq,
    );

ChatSummary chat({
  required String lastSenderId,
  required int seq,
  required int otherRead,
}) =>
    ChatSummary(
      id: 'c1',
      type: ChatType.direct,
      title: 'سارة',
      myRole: ChatRole.member,
      seq: seq,
      lastSenderId: lastSenderId,
      members: <ChatMemberInfo>[
        member('me', 0),
        member('other', otherRead),
      ],
    );

void main() {
  test('آخر رسالة مش منّي = مفيش علامة', () {
    final c = chat(lastSenderId: 'other', seq: 10, otherRead: 0);
    expect(c.lastMessageTickFor('me'), ChatLastMessageTick.none);
  });

  test('آخر رسالة منّي والطرف التاني لسه ما قراش = ✓', () {
    final c = chat(lastSenderId: 'me', seq: 10, otherRead: 9);
    expect(c.lastMessageTickFor('me'), ChatLastMessageTick.sent);
  });

  test('الطرف التاني قرا لآخر seq = ✓✓', () {
    final c = chat(lastSenderId: 'me', seq: 10, otherRead: 10);
    expect(c.lastMessageTickFor('me'), ChatLastMessageTick.read);
  });

  test('الجروب: العلامة زرقا لما كل الأعضاء التانيين يقرأوا', () {
    final c = ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: 'فريق',
      myRole: ChatRole.member,
      seq: 7,
      lastSenderId: 'me',
      members: <ChatMemberInfo>[
        member('me', 7),
        member('a', 7),
        member('b', 6),
      ],
    );
    expect(c.lastMessageTickFor('me'), ChatLastMessageTick.sent);
    final allRead = ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: 'فريق',
      myRole: ChatRole.member,
      seq: 7,
      lastSenderId: 'me',
      members: <ChatMemberInfo>[
        member('me', 7),
        member('a', 7),
        member('b', 7),
      ],
    );
    expect(allRead.lastMessageTickFor('me'), ChatLastMessageTick.read);
  });
}
