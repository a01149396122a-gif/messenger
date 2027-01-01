import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الفتح من إشعار أو لينك على مجموعة اتطردت منها: الشات مش بس بيتقفل
/// للكتابة — رسايله اللي في الذاكرة بتتفضى والشاشة بتقفل.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('فتح من لينك على مجموعة اتطردت منها: الشاشة بتقفل', (tester) async {
    final ChatSummary room = groupChat();
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[room],
      messages: <String, List<ChatMessage>>{
        room.id: <ChatMessage>[
          message(id: 'm1', chatId: room.id, seq: 1, content: 'رسالة قديمة'),
        ],
      },
    );
    repo.member = false;
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ChatScreen(
                  repository: repo,
                  me: repo.me,
                  chat: room,
                ),
              ),
            ),
            child: const Text('افتح'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);

    expect(find.byType(ChatScreen), findsNothing,
        reason: 'شات مجموعة مش عضو فيها ما يفضلش مفتوح');
    expect(find.text('رسالة قديمة'), findsNothing,
        reason: 'الرسايل المحفوظة في الذاكرة لازم تتفضى');
    expect(find.text('افتح'), findsOneWidget, reason: 'رجعنا للشاشة اللي تحتها');
  });
}
