// P1-5: السكرول ما بيعملش شغل قياس/حساب كل فريم.
//
// ثلاثة أشياء كانت بتتنفّذ في مسار السكرول:
// ١) `_metaWidth` و`_quoteMinWidth` بينادوا `TextPainter.layout()` جوه
//    `build()` — تشكيل HarfBuzz عربي على الـUI thread لكل فقاعة ظاهرة.
// ٢) `_displayKeyNow` كان فيها `second` دايمًا، فكاش العرض بيتكسر كل ثانية
//    و`_computeDisplay` بتلف على كل الرسايل.
// ٣) كل بناء كان بيجدول `_refreshAutoplay` اللي بيلف على الرسايل ويعمل
//    `localToGlobal` لكل فيديو.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatMessage _msg(int seq, {String? replyToId}) => ChatMessage(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      senderId: seq.isEven ? 'me' : 'friend',
      content: 'رسالة رقم $seq',
      createdAt: DateTime(2026, 12, 20, 10, 30).add(Duration(minutes: seq)),
      replyTo: replyToId,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('١٢ فريم سكرول: صفر حساب قايمة وصفر لفّ autoplay',
      (WidgetTester tester) async {
    final List<ChatMessage> messages = <ChatMessage>[
      for (int i = 1; i <= 60; i++)
        _msg(i, replyToId: i % 3 == 0 ? 'm${i - 1}' : null),
    ];
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': messages},
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // بعد ما الشاشة استقرّت: نصفّر العدّادات ونقيس السكرول لوحده.
    ChatScreen.debugTextMeasures = 0;
    ChatScreen.debugTextMeasureHits = 0;
    ChatScreen.debugDisplayBuilds = 0;
    ChatScreen.debugAutoplaySweeps = 0;

    for (int i = 0; i < 12; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, 40));
      await tester.pump();
    }

    expect(
      ChatScreen.debugDisplayBuilds,
      0,
      reason: 'حساب القايمة اتعمل ${ChatScreen.debugDisplayBuilds} مرة أثناء '
          '١٢ فريم — مفتاح العرض لسه بيتكسر كل ثانية',
    );
    expect(
      ChatScreen.debugAutoplaySweeps,
      lessThanOrEqualTo(3),
      reason: '${ChatScreen.debugAutoplaySweeps} لفّة على الرسايل في ١٢ فريم',
    );
    expect(
      ChatScreen.debugTextMeasures,
      lessThan(40),
      reason: '${ChatScreen.debugTextMeasures} قياس نص (TextPainter.layout) '
          'في ١٢ فريم — القياس مش متخزّن',
    );
  });
}
