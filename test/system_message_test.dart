import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// رسايل النظام (مكالمة فائتة...) سطر في نص المحادثة مش فقاعة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('سطر نظام: من غير اسم مرسل ولا علامات ولا قائمة', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          ChatMessage(
            id: 's1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'friend',
            type: 'system',
            content: 'مكالمة صوتية فائتة',
            createdAt: DateTime(2026, 12, 20, 10, 30),
          ),
        ],
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مكالمة صوتية فائتة'), findsOneWidget);
    // اسم المحادثة في الهيدر بس — مفيش اسم مرسل جوه الفقاعة/السطر.
    expect(find.text('سارة'), findsOneWidget);
    // مفيش علامات قراءة/وقت للرسالة دي.
    expect(find.byIcon(Icons.done_all_rounded), findsNothing);

    // الضغط المطول ما بيفتحش قائمة الرسالة.
    await tester.longPress(find.text('مكالمة صوتية فائتة'));
    await tester.pumpAndSettle();
    expect(find.text('رد على الرسالة'), findsNothing);
  });
}
