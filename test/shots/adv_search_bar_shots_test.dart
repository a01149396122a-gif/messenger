@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

/// لقطة شريط البحث في الهيدر: عدّاد + سهمين + فلاتر.
void main() {
  testWidgets('شريط البحث 412', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chat = groupChat();
    final messages = <ChatMessage>[
      ChatMessage(
        id: 'm1',
        chatId: chat.id,
        seq: 60,
        senderId: 'friend',
        content: 'عقد الإيجار الجديد',
        type: 'text',
        createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
      ),
      ChatMessage(
        id: 'm2',
        chatId: chat.id,
        seq: 40,
        senderId: 'me',
        content: 'عقد الإيجار القديم',
        type: 'text',
        createdAt: DateTime.now().subtract(const Duration(days: 2)),
      ),
      ChatMessage(
        id: 'm3',
        chatId: chat.id,
        seq: 20,
        senderId: 'friend',
        content: 'عقد الشقة',
        type: 'text',
        createdAt: DateTime.now().subtract(const Duration(days: 4)),
      ),
      for (var i = 1; i <= 12; i++)
        ChatMessage(
          id: 'f$i',
          chatId: chat.id,
          seq: i,
          senderId: 'friend',
          content: 'رسالة عادية $i',
          type: 'text',
          createdAt: DateTime.now().subtract(Duration(days: 5, minutes: i)),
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
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    ));
    await tester.pumpAndSettle();
    // البحث في الهيدر بقى من ⋮ «خيارات المحادثة» → «بحث» (التولتيب القديم
    // «دوّر في المحادثة» اتنقل لشيت الرسايل القديم بس).
    await tester.tap(find.byTooltip('خيارات المحادثة').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بحث').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'عقد');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('adv_search_bar_412.png'));
    // مؤقت التحديد بيفضل شغال بعد اللقطة — بنفرّغه قبل ما التست يخلص.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
