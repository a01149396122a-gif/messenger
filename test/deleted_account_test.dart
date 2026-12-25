import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';

void main() {
  ChatSummary direct(List<ChatMemberInfo> members) => ChatSummary(
        id: 'chat-1',
        type: ChatType.direct,
        title: '',
        members: members,
        myRole: ChatRole.owner,
        seq: 3,
      );

  test('الطرف التاني لو حسابه اتحذف بيظهر "حساب محذوف" مش uuid', () {
    final chat = direct(<ChatMemberInfo>[
      const ChatMemberInfo(userId: 'me', username: 'me', displayName: 'أنا', role: ChatRole.owner),
    ]);
    expect(chat.titleFor('me'), deletedAccountLabel);
    expect(chat.nameOf(''), deletedAccountLabel);
    expect(chat.nameOf('ghost-uid'), deletedAccountLabel);
  });

  test('اسم عضو عادي بيفضل زي ما هو', () {
    final chat = direct(<ChatMemberInfo>[
      const ChatMemberInfo(userId: 'me', username: 'me', displayName: 'أنا', role: ChatRole.owner),
      const ChatMemberInfo(userId: 'u2', username: 'sara', displayName: 'سارة', role: ChatRole.member),
    ]);
    expect(chat.titleFor('me'), 'سارة');
    expect(chat.nameOf('u2'), 'سارة');
  });

  test('رسالة من حساب محذوف بتتعرف من غير ما تقع', () {
    final message = ChatMessage.fromMap(<String, dynamic>{
      'id': 'm1',
      'chat_id': 'chat-1',
      'seq': 1,
      'sender_id': null,
      'content': 'رسالة قديمة',
      'created_at': DateTime.now().toIso8601String(),
    });
    expect(message.isDeletedSender, isTrue);
    expect(message.content, 'رسالة قديمة');
  });
}
