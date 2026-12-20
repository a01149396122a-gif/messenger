import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// فاصل «رسائل جديدة» لازم يظهر مرة واحدة مهما كان عدد غير المقروء.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('فاصل واحد قبل أول رسالة غير مقروءة', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          for (var i = 1; i <= 6; i++)
            ChatMessage(
              id: 'm$i',
              chatId: 'chat-1',
              seq: i,
              senderId: 'friend',
              content: 'رسالة $i',
              createdAt: DateTime(2026, 12, 20, 10, i),
            ),
        ],
      },
    );
    // آخر رسالة قراها المستخدم = 2، فالباقي غير مقروء.
    final chat = directChat(myLastReadSeq: 2, unreadCount: 4);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: ChatScreen(repository: repo, me: repo.me, chat: chat),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('رسايل جديدة'), findsOneWidget);
  });
}
