import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/sync_limits.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// التقليم (آخر [kMaxHeldMessages] رسالة في الذاكرة) ما يرميش أي رسالة
/// معروضة على الشاشة.
///
/// العيب اللي كان: المستخدم طالع فوق يقرأ القديم، رسالة جديدة وصلت،
/// التقليم شال **أقدم** الرسايل — وهي اللي قدامه بالظبط — فالقايمة نطت
/// من مكانها والرسالة اللي بيقراها اختفت.
ChatMessage _message(int seq) => ChatMessage(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      senderId: seq.isEven ? 'friend' : 'me',
      content: 'رسالة $seq',
      createdAt: DateTime(2026, 12, 20, 10, 0).add(Duration(minutes: seq)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('رسالة جديدة مش بتشيل الرسايل القديمة اللي المستخدم واقف عليها',
      (tester) async {
    final loaded = <ChatMessage>[
      for (var i = 1; i <= kMaxHeldMessages; i++) _message(i),
    ];
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': loaded},
    );
    final live = StreamController<List<ChatMessage>>.broadcast();
    repo.watchController = live;
    addTearDown(live.close);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    live.add(loaded);
    await tester.pumpAndSettle();

    // المستخدم طالع فوق لحد أقدم رسالة (القايمة معكوسة: السحب لتحت = أقدم).
    await tester.dragUntilVisible(
      find.text('رسالة 1'),
      find.byType(ListView),
      const Offset(0, 400),
    );
    await tester.pumpAndSettle();
    expect(find.text('رسالة 1'), findsOneWidget);

    // رسالة جديدة وصلت وهو واقف فوق.
    live.add(<ChatMessage>[_message(kMaxHeldMessages + 1)]);
    await tester.pump();
    await tester.pumpAndSettle();

    // الرسالة اللي كان بيقراها لسه مكانها — التقليم ما لمسهاش.
    expect(find.text('رسالة 1'), findsOneWidget);
  });
}
