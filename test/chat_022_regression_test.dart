// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('الرجوع لآخر الشات ما يسيبش «أمس» في هيدر المحادثة',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          for (var i = 1; i <= 24; i++)
            message(
              id: 'y$i',
              chatId: 'chat-1',
              seq: i,
              content: 'قديم $i',
              createdAt: yesterday.add(Duration(minutes: i)),
            ),
          for (var i = 1; i <= 4; i++)
            message(
              id: 't$i',
              chatId: 'chat-1',
              seq: 24 + i,
              content: 'جديد $i',
              createdAt: now.add(Duration(minutes: i)),
            ),
        ],
      },
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pump(const Duration(milliseconds: 400));
    final list = find.byType(ListView).first;
    await tester.drag(list, const Offset(0, 1100));
    await tester.pump(const Duration(milliseconds: 120));

    final scrollable = find.descendant(
      of: list,
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(position.minScrollExtent);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pump(const Duration(milliseconds: 80));

    // The date text remains mounted for the cross-fade, but at the latest
    // position its header opacity is zero and the conversation title is shown.
    final dayText = find.text('أمس');
    expect(dayText, findsOneWidget);
    final opacityParents = find.ancestor(
      of: dayText,
      matching: find.byType(Opacity),
    );
    expect(
      opacityParents
          .evaluate()
          .map((element) => (element.widget as Opacity).opacity),
      contains(0.0),
    );
    expect(find.text(directChat().titleFor(repo.me.id)), findsOneWidget);
  });
}
