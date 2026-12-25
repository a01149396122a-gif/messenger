import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _chat() => const ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: 'friend',
          role: ChatRole.member,
          username: 'amr',
          displayName: 'عمرو',
        ),
      ],
    );

/// رسالة قديمة (٠٦:٥٠) موجودة على السيرفر، بس نسختها اللي على الجهاز
/// لسه شايلة seq محلي (2^40+) من غير localStatus — الحالة اللي بيوصلها
/// الكاش/الطابور بعد إعادة تشغيل، واللي كانت بتعرض ساعة أبدية.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
    });
  });

  testWidgets('old message stuck pending', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final yesterday = DateTime(2026, 12, 25, 18, 50);
    final messages = <ChatMessage>[
      ChatMessage(
        id: 'm1',
        chatId: 'chat-1',
        seq: 1,
        senderId: 'friend',
        content: 'الرسالة دي جاية من عمرو',
        createdAt: yesterday.subtract(const Duration(minutes: 3)),
      ),
      ChatMessage(
        id: 'local-m2',
        chatId: 'chat-1',
        seq: 0,
        senderId: 'me',
        content: 'والرسالة دي طالعة مني الساعة ٦:٥٠',
        createdAt: yesterday,
        clientMsgId: 'c-m2',
      ),
      ChatMessage(
        id: 'm3',
        chatId: 'chat-1',
        seq: 3,
        senderId: 'friend',
        content: 'وصلت، تمام',
        createdAt: yesterday.add(const Duration(minutes: 2)),
      ),
    ];
    final repo = FakeRepository(
      me: _me,
      chats: <ChatSummary>[_chat()],
      messages: <String, List<ChatMessage>>{'chat-1': messages},
      // مفيش صفحات أقدم على «السيرفر»: نمنع سحب لا نهائي في الاختبار.
      serverMessages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    repo.readCeiling = 3;
    repo.deliveredCeiling = 3;

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: _me, chat: _chat()),
    ));
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    debugPrint('CLOCKS=${find.byIcon(Icons.schedule_rounded).evaluate().length}');
    expect(tester.takeException(), isNull);
    final String dir = Platform.environment['SHOT_DIR'] ?? 'shots';
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$dir/clock_320.png'),
    );
  });
}
