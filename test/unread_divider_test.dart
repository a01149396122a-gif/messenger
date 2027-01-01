import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// محادثة فيها آخر رسالة مقروءة رقم [readSeq] وعدد غير مقروء [unread].
ChatSummary chatWithUnread({required int readSeq, required int unread}) =>
    ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 6,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(userId: 'me', role: ChatRole.owner, username: 'a', displayName: 'أنا'),
        ChatMemberInfo(userId: 'friend', role: ChatRole.member, username: 's', displayName: 'سارة'),
      ],
      lastMessageText: 'آخر رسالة',
      lastMessageAt: DateTime(2026, 12, 20, 10, 30),
      myLastReadSeq: readSeq,
      unreadCount: unread,
    );

Widget app(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('رسايل جديدة من الطرف التاني: فاصل واحد بس', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[chatWithUnread(readSeq: 2, unread: 2)],
      messages: {
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'قديمة 1'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'قديمة 2'),
          message(id: 'm3', chatId: 'chat-1', seq: 3, content: 'جديدة 1'),
          message(id: 'm4', chatId: 'chat-1', seq: 4, content: 'جديدة 2'),
        ],
      },
    );
    await tester.pumpWidget(app(repo, chatWithUnread(readSeq: 2, unread: 2)));
    await tester.pumpAndSettle();

    expect(find.text('رسايل جديدة'), findsOneWidget);
  });

  testWidgets('الجديد كله مني أنا: مفيش فاصل خالص', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[chatWithUnread(readSeq: 2, unread: 2)],
      messages: {
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'قديمة'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'قديمة'),
          message(id: 'm3', chatId: 'chat-1', seq: 3, senderId: 'me', content: 'بعتها أنا'),
          message(id: 'm4', chatId: 'chat-1', seq: 4, senderId: 'me', content: 'وبعتها تاني'),
        ],
      },
    );
    await tester.pumpWidget(app(repo, chatWithUnread(readSeq: 2, unread: 2)));
    await tester.pumpAndSettle();

    expect(find.text('رسايل جديدة'), findsNothing);
  });
}
