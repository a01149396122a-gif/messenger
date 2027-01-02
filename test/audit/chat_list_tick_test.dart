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


  test('رسالة لسه في الطابور = ساعة ⏱ (زي واتساب)', () {
    final c = chat(lastSenderId: 'me', seq: 10, otherRead: 10);
    expect(
      c.lastMessageTickFor('me', pending: true),
      ChatLastMessageTick.pending,
      reason: 'الرسالة المستنية مش على السيرفر، فالعلامة ساعة مش ✓✓ أزرق',
    );
  });

  test('رسالة مستنية من الطرف التاني = مفيش علامة', () {
    final c = chat(lastSenderId: 'other', seq: 10, otherRead: 10);
    expect(c.lastMessageTickFor('me', pending: true), ChatLastMessageTick.none);
  });

  test('مرسل المعاينة المحلية هو اللي بيحدد العلامة', () {
    // آخر رسالة على السيرفر من الطرف التاني، وفيه رسالة منّي لسه في الطابور:
    // اللي بيتعرض في الصف رسالتي، فعلامتها ساعة.
    final c = chat(lastSenderId: 'other', seq: 10, otherRead: 10);
    expect(
      c.lastMessageTickFor('me', pending: true, previewSenderId: 'me'),
      ChatLastMessageTick.pending,
    );
  });

  test('الجروب من group_min_read_seq (اللي الـview بيحسبه) مش من الأعضاء', () {
    // الـview بيرجّع `last_read_seq` فاضي في الجروبات، فالحساب من الأعضاء
    // كان بيرجّع صفر دايمًا والعلامة ما بتبقاش زرقا أبدًا.
    ChatSummary group(int? minRead) => ChatSummary(
          id: 'g1',
          type: ChatType.group,
          title: 'فريق',
          myRole: ChatRole.member,
          seq: 7,
          lastSenderId: 'me',
          groupMinReadSeq: minRead,
          members: <ChatMemberInfo>[member('me', 7), member('a', 0)],
        );
    expect(group(7).lastMessageTickFor('me'), ChatLastMessageTick.read);
    expect(group(6).lastMessageTickFor('me'), ChatLastMessageTick.sent);
    expect(group(0).lastMessageTickFor('me'), ChatLastMessageTick.sent);
  });

  test('الصف المحفوظ في الكاش بيرجّع group_min_read_seq زي ما هو', () {
    final c = ChatSummary(
      id: 'g2',
      type: ChatType.group,
      title: 'فريق',
      myRole: ChatRole.member,
      seq: 5,
      lastSenderId: 'me',
      groupMinReadSeq: 5,
      members: <ChatMemberInfo>[member('me', 5), member('a', 0)],
    );
    final restored = ChatSummary.fromMap(c.toMap());
    expect(restored.groupMinReadSeq, 5);
    expect(restored.lastMessageTickFor('me'), ChatLastMessageTick.read);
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
