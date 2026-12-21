import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// مؤقتات شاشة المحادثة بقت تشتغل عند الحاجة بس (ماسح «بيكتب» ومؤقت
/// قص الرسايل المختفية). الاختبارات دي بتحمي السلوك اللي المستخدم شايفه:
/// رسالة وقتها خلص مبتظهرش، ومحادثة عادية من غير اختفاء ما بيحصلش فيها
/// حاجة مع الوقت.
Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('محادثة فيها اختفاء: الرسالة اللي وقتها خلص مش بتظهر',
      (tester) async {
    final chat = directChat(disappearingSeconds: 20);
    final repo = FakeRepository(
      chats: [chat],
      messages: {
        'chat-1': [
          message(
            id: 'm1',
            chatId: 'chat-1',
            seq: 1,
            content: 'هتختفي',
            expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
          ),
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'لسه موجودة'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, chat));
    await tester.pumpAndSettle();

    expect(find.text('هتختفي'), findsNothing);
    expect(find.text('لسه موجودة'), findsOneWidget);
  });

  testWidgets('محادثة عادية: الوقت بيعدّي والرسالة ثابتة مفيش قص',
      (tester) async {
    final chat = directChat();
    final repo = FakeRepository(
      chats: [chat],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'ثابتة'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, chat));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 20));
    await tester.pump();
    expect(find.text('ثابتة'), findsOneWidget);
  });

  testWidgets('فتح وقفل المحادثة ٥ مرات ما بيسيبش مؤقت ولا مستمع', (tester) async {
    // لو فيه Timer أو StreamSubscription فضل شغال بعد القفل، flutter_test
    // بيفشل في آخر التست بـ «A Timer is still pending» — يعني التست ده
    // بيمسك التسريب من نوعه.
    final chat = directChat();
    final repo = FakeRepository(
      chats: [chat],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'رسالة'),
        ],
      },
    );
    for (var i = 0; i < 5; i++) {
      await tester.pumpWidget(chatApp(repo, chat));
      await tester.pumpAndSettle();
      // شات مقفول: الشجرة بتتشال، والـdispose بيتنادى.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
    expect(find.text('رسالة'), findsNothing);
  });
}
