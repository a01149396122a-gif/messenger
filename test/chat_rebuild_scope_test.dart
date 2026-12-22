import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_text_bubble.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// المكسب من PR الأداء: تغيير حالة زي الشبكة أو «بيكتب…» بيعيد بناء
/// اللي بيقراها بس، مش الشاشة كلها.
///
/// القياس بالودجت نفسه: لو القايمة اتبنت تاني، الفقاعات بتتعمل من جديد
/// و`element.widget` بيتغيّر؛ لو ما اتبنتش، نفس الـinstance بيفضل زي ما
/// هو. يعني العدّ ده هو عدد مرات بناء القايمة من غير أي عداد في كود
/// الإنتاج.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('تغيير الشبكة مابيعيدش بناء قايمة الرسايل', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    addTearDown(() => NetworkStatus.instance.debugSetOnline(true));

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          for (var i = 1; i <= 30; i++)
            message(
              id: 'm$i',
              chatId: 'chat-1',
              seq: i,
              content: 'رسالة رقم $i',
            ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    final bubbles = find.byType(ChatTextBubble);
    expect(bubbles, findsWidgets, reason: 'مفيش فقاعات ظاهرة');
    final before = tester.widgetList<ChatTextBubble>(bubbles).toList();

    // الشبكة تقطع: بانر الانقطاع بيظهر، والقايمة المفروض ماتتبنيش.
    NetworkStatus.instance.debugSetOnline(false);
    await tester.pump();

    expect(
      find.byType(OutboxBar),
      findsOneWidget,
      reason: 'بانر الانقطاع ما ظهرش — يبقى الإشارة مش واصلة للشاشة',
    );

    final after = tester.widgetList<ChatTextBubble>(bubbles).toList();
    expect(after.length, before.length);
    for (var i = 0; i < before.length; i++) {
      expect(
        identical(before[i], after[i]),
        isTrue,
        reason: 'الفقاعة رقم $i اتبنت تاني مع تغيير الشبكة',
      );
    }
  });
}
