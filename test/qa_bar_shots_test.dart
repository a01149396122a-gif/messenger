import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  for (final List<Object> c in <List<Object>>[
    <Object>['412', const Size(412, 915)],
    <Object>['360', const Size(360, 800)],
  ]) {
    testWidgets('bar ${c[0]}', (tester) async {
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'الرسالة الأولى'),
            message(id: 'm2', chatId: 'chat-1', seq: 2, senderId: 'me', content: 'ردي أنا', createdAt: DateTime.now()),
          ],
        },
      );
      tester.view.physicalSize = c[1] as Size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(theme: AppTheme.dark(), home: ChatScreen(repository: repo, me: repo.me, chat: directChat())));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('الرسالة الأولى').first);
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/qa/bar_${c[0]}.png'));
    });
  }
}
