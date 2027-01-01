import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';

/// بيانات وهمية مشتركة لاختبارات تمريرة التصميم (لقطات + تدقيق اللمس).

const AppUser polishMe = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  avatarUrl: avatarMan1,
  onboarded: true,
);

ChatSummary polishDirect({
  required String id,
  required String uid,
  required String name,
  String? avatar,
  required String preview,
  required int minutes,
  int unread = 0,
}) =>
    ChatSummary(
      id: id,
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
          avatarUrl: avatarMan1,
        ),
        ChatMemberInfo(
          userId: uid,
          role: ChatRole.member,
          username: name,
          displayName: name,
          avatarUrl: avatar,
        ),
      ],
      lastMessageText: preview,
      lastMessageAt:
          DateTime(2026, 12, 20, 21, 40).subtract(Duration(minutes: minutes)),
      lastSenderId: uid,
      unreadCount: unread,
    );

FakeRepository polishChatsRepo() => FakeRepository(
      me: polishMe,
      chats: <ChatSummary>[
        polishDirect(
          id: 'c1',
          uid: 'sara',
          name: 'سارة',
          avatar: avatarWoman1,
          preview: 'تمام، نتقابل الساعة ٧',
          minutes: 2,
          unread: 2,
        ),
        polishDirect(
          id: 'c2',
          uid: 'mona',
          name: 'منى',
          avatar: avatarWoman2,
          preview: 'ابعتلي الملف لما تخلص',
          minutes: 40,
        ),
        polishDirect(
          id: 'c3',
          uid: 'khaled',
          name: 'خالد',
          preview: 'أبشر',
          minutes: 120,
        ),
      ],
    );

ChatSummary polishChatSummary() => ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 6,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
          avatarUrl: avatarMan1,
        ),
        ChatMemberInfo(
          userId: 'friend',
          role: ChatRole.member,
          username: 'sara',
          displayName: 'سارة',
          avatarUrl: avatarWoman1,
        ),
      ],
      lastMessageText: 'تمام، نتقابل بكره',
      lastMessageAt: DateTime(2026, 12, 20, 10, 32),
    );

FakeRepository polishChatRepo() {
  final base = DateTime(2026, 12, 20, 10, 24);
  ChatMessage msg(String id, int seq, String text,
          {String sender = 'friend', int minutes = 0}) =>
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: sender,
        content: text,
        createdAt: base.add(Duration(minutes: minutes)),
      );
  final repo = FakeRepository(
    me: polishMe,
    chats: <ChatSummary>[polishChatSummary()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        msg('m1', 1, 'إزيك يا عبدالله، أخبار الشغل إيه؟'),
        msg('m2', 2, 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح',
            sender: 'me', minutes: 2),
        msg('m3', 3, 'جامد والله، ألف مبروك', minutes: 4),
        msg('m4', 4, 'ربنا يكرمك. هتيجي القعدة بكره؟', sender: 'me', minutes: 6),
        msg('m5', 5, 'أكيد، نتقابل بكره الساعة ٧', minutes: 7),
        msg('m6', 6, 'تمام، نتقابل بكره', sender: 'me', minutes: 8),
      ],
    },
  );
  repo.lastSeen['friend'] = DateTime(2020, 1, 2, 21, 42);
  repo.readCeiling = 6;
  return repo;
}
