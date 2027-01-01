// شريط التفاعل تحت الرسالة: الدوس بيفتح «مين عمل التفاعل» (سلوك واتساب)،
// والدوس المطول بيدّي تبديل سريع، واسمي في القايمة بيشيل تفاعلي.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Future<FakeRepository> _open(WidgetTester tester) async {
  final chat = directChat();
  final repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{
      chat.id: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          chatId: chat.id,
          seq: 1,
          senderId: 'friend',
          content: 'أهلاً بيك',
          type: 'text',
          createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
        ),
      ],
    },
  );
  repo.reactions['m1'] = const ReactionSummary(
    counts: <String, int>{'❤️': 2},
    mine: '❤️',
    reactors: <String, List<String>>{
      '❤️': <String>['me', 'friend'],
    },
  );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatScreen(repository: repo, me: repo.me, chat: chat),
  ));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('الدوس على شريط التفاعل بيفتح قايمة اللي عملوه', (tester) async {
    final repo = await _open(tester);
    expect(find.textContaining('❤️'), findsWidgets);

    await tester.tap(find.textContaining('❤️').last);
    await tester.pumpAndSettle();

    // القايمة فيها اسمي واسم صاحبي.
    expect(find.text('انت (دوس تشيل تفاعلك)'), findsOneWidget);
    // «سارة» موجودة في الهيدر كمان، فبنتأكد إنها ظاهرة (في القايمة والهيدر).
    expect(find.text('سارة'), findsWidgets);
    // الدوس ماغيّرش تفاعلي (ده كان السلوك القديم).
    expect(repo.calls.where((c) => c.startsWith('toggleReaction')), isEmpty);
  });

  testWidgets('الدوس المطول بيدّي تبديل سريع', (tester) async {
    final repo = await _open(tester);
    await tester.longPress(find.textContaining('❤️').last);
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('toggleReaction:m1:❤️')).length,
        1);
  });

  testWidgets('اسمي في القايمة بيشيل تفاعلي', (tester) async {
    final repo = await _open(tester);
    await tester.tap(find.textContaining('❤️').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('انت (دوس تشيل تفاعلك)'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('toggleReaction:m1:❤️')).length,
        1);
  });
}
