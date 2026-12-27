// `_flushRead` بيقارن قراءتي بـ**آخر رقم في المحادثة**، مش بسقف قراءة
// الطرف التاني.
//
// العيب (مراجعة خارجية): الكود كان بيقرا `fetchCeilings(chatId).read`، وده
// `chat_read_ceiling` = أعلى `last_read_seq` عند الطرف التاني (أو أقل رقم
// في الجروب) — الرقم بتاع علامة ✓✓، مش بتاع قراءتي. لو الطرف التاني قرا
// أبعد مني، إعادة المحاولة كانت بتبعت `mark_read` برقم أكبر من اللي شفته
// — رسايل ماقرتهاش تتعلم مقروءة والشارة تختفي.
//
// flutter test test/read_flush_ceiling_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

ChatSummary chatWith(int seq) => ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: 'سارة',
      myRole: ChatRole.owner,
      seq: seq,
      myLastReadSeq: 0,
      unreadCount: seq,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
    );

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mark_read مابيتبعتش برقم أكبر من آخر رسالة في المحادثة',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const int chatSeq = 3;
    final repo = FakeRepository(
      chats: <ChatSummary>[chatWith(chatSeq)],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          ChatMessage(
              id: 'm1',
              chatId: 'chat-1',
              seq: 1,
              senderId: 'friend',
              content: 'أولى',
              type: 'text',
              createdAt: DateTime(2026, 12, 27, 19)),
        ],
      },
    );
    // الطرف التاني قرا لحد ٩٩ (سقف ✓✓)، والمحادثة نفسها عند ٣.
    repo.readCeiling = 99;

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext c, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chatWith(chatSeq)),
    ));
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));

    final readCalls = repo.calls
        .where((String c) => c.startsWith('markRead:'))
        .map((String c) => int.parse(c.split(':')[1]))
        .toList();
    expect(readCalls, isNotEmpty, reason: 'مفيش أي mark_read اتبعت');
    for (final int seq in readCalls) {
      expect(seq, lessThanOrEqualTo(chatSeq),
          reason: 'mark_read اتبعت برقم $seq والمحادثة عند $chatSeq — '
              'قراءة لرسايل ماجتش');
    }
    await tester.pump(const Duration(minutes: 2));
  });
}
