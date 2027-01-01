import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// الـFAB («النزول لآخر المحادثة») كان بيركب فوق زر الإرسال، فضغطة
/// الإرسال كانت بتنزل القايمة والرسالة ما بتتبعتش.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('FAB مش بيركب على زر الإرسال والرسالة بتتبعت', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          for (var i = 1; i <= 40; i++)
            message(id: 'm$i', chatId: 'chat-1', seq: i, content: 'رسالة $i'),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    // نسكرول لفوق عشان الـFAB يظهر.
    await tester.drag(find.byType(ListView).first, const Offset(0, 400));
    await tester.pumpAndSettle();

    // زر «النزول لآخر المحادثة» بقى InkWell/CustomPaint مش FAB، فبندوّر
    // عليه بأيقونته.
    final fab = find.byIcon(Icons.keyboard_arrow_down_rounded);
    expect(fab, findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'رسالة اختبار');
    await tester.pump();

    final send = find.byIcon(Icons.send_rounded);
    expect(send, findsOneWidget);

    // زر الإرسال والـFAB مايتلاقوش.
    final sendRect = tester.getRect(send);
    final fabRect = tester.getRect(fab);
    expect(sendRect.overlaps(fabRect), isFalse,
        reason: 'الـFAB بيركب على زر الإرسال');

    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(repo.calls.any((c) => c.startsWith('sendMessage:رسالة اختبار')), isTrue);
  });
}
