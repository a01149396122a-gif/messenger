import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// «تحديد الكل» في وضع التحديد: بدل الدوس على كل رسالة واحدة واحدة.
Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('تحديد الكل بيحدد الرسايل الظاهرة', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أولى'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'تانية'),
          message(id: 'm3', chatId: 'chat-1', seq: 3, content: 'تالتة'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('تانية'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحديد رسايل'));
    await tester.pumpAndSettle();

    // واحدة محددة لحد دلوقتي.
    expect(find.textContaining('محدد'), findsOneWidget);

    await tester.tap(find.byTooltip('تحديد الكل'));
    await tester.pumpAndSettle();

    expect(find.text('٣ محدد'), findsOneWidget);
  });
}
