import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// «احذفها من عندي»: الرسالة تختفي من حسابي أنا بس.
///
/// قبل كده كان فيه حذف للجميع بس (أو تحديد متعدد). الرسالة اللي جاية من
/// الطرف التاني مكنش ليها طريق تتشال من عندي غير إن المحادثة كلها تمسح.
Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('رسالة من الطرف التاني: «احذفها من عندي» تنادي الريبو وتشيلها',
      (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'من غيري'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'باقية'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('من غيري'));
    await tester.pumpAndSettle();

    expect(find.text('احذفها من عندي'), findsOneWidget);
    // القائمة أطول من الشاشة، والبند في آخرها: لازم ننزّل له الأول.
    await tester.ensureVisible(find.text('احذفها من عندي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('احذفها من عندي'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('deleteMyMessages:1'));
    expect(find.textContaining('من غيري'), findsNothing);
    // الرسالة التانية ما اتلمستش.
    expect(find.textContaining('باقية'), findsOneWidget);
  });

  testWidgets('الحذف من عندي موجود كمان على رسالتي أنا', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(
            id: 'm1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'me',
            content: 'رسالتي',
          ),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('رسالتي'));
    await tester.pumpAndSettle();

    expect(find.text('احذفها من عندي'), findsOneWidget);
    expect(find.text('حذف للجميع'), findsOneWidget);
  });
}
