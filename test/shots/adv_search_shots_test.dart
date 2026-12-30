@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/search_messages_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

/// لقطة البحث المتقدم بعد الفيكس: فلاتر التاريخ والمرسل ظاهرة.
void main() {
  testWidgets('البحث المتقدم 412', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chat = groupChat();
    final messages = <ChatMessage>[
      ChatMessage(
        id: 'm1',
        chatId: chat.id,
        seq: 3,
        senderId: 'friend',
        content: 'عقد الإيجار الجديد',
        type: 'text',
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      ChatMessage(
        id: 'm2',
        chatId: chat.id,
        seq: 2,
        senderId: 'me',
        content: 'عقد الإيجار القديم',
        type: 'text',
        createdAt: DateTime.now().subtract(const Duration(days: 20)),
      ),
      ChatMessage(
        id: 'm3',
        chatId: chat.id,
        seq: 1,
        senderId: 'friend',
        content: 'فاتورة الكهرباء',
        type: 'text',
        createdAt: DateTime.now().subtract(const Duration(days: 3)),
      ),
    ];
    final repo = FakeRepository(
      chats: <ChatSummary>[chat],
      messages: <String, List<ChatMessage>>{chat.id: messages},
    );
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: SearchMessagesSheet(
          repository: repo,
          chatId: chat.id,
          localMessages: messages,
          senderNameOf: chat.nameOf,
          myId: 'me',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'عقد');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('adv_search_412.png'));
  });
}
