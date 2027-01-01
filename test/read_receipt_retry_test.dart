import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// علامة القراءة ما تعلقش «غير مقروءة» عند الطرف التاني لو أول بلاغ فشل.
///
/// قبل كده markRead كان بيتبعت مرة واحدة؛ لو النت قطع في اللحظة دي،
/// `_lastReadSent` بيتصفّر بس مفيش حاجة بتعيد المحاولة — فالرسالة تفضل
/// ✓✓ رمادية عند صاحبها وهو شايف إنها اتقرأت.
ChatMessage _incoming(int seq) => ChatMessage(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: 'رسالة $seq',
      createdAt: DateTime(2026, 12, 20, 10, 0).add(Duration(minutes: seq)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('markRead فشل مرة → بيتعاد تلقائيًا في الدورة الجاية',
      (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': <ChatMessage>[_incoming(1), _incoming(2)],
      },
    )..markReadError = Exception('network down');

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 700));

    final firstAttempts =
        repo.calls.where((c) => c.startsWith('markRead')).length;
    expect(firstAttempts, greaterThan(0));

    // الدورة الدورية (٦٠ ثانية): محاولة تانية بنفس آخر seq.
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();

    final afterTick =
        repo.calls.where((c) => c == 'markRead:2').length;
    expect(afterTick, greaterThanOrEqualTo(2));
  });
}
