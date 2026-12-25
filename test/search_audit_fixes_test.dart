import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/search_messages_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ChatMessage text(String id, int seq, String body) => ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: 'friend',
        content: body,
        type: 'text',
        createdAt: DateTime(2026, 12, 22, 10, seq),
      );

  Future<void> open(WidgetTester tester, FakeRepository repo) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: SearchMessagesSheet(
            repository: repo,
            chatId: 'chat-1',
            localMessages: <ChatMessage>[
              text('m1', 1, 'رسالة عن الشغل'),
              text('m2', 2, 'صورة من الرحلة'),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('بحث فاضي مع فلتر نوع مش بيرجّع رسايل مش من النوع',
      (tester) async {
    final repo = FakeRepository();
    await open(tester, repo);

    // اختيار «صور» من غير كلمة: القايمة بتبقى وسايط المحادثة بس.
    await tester.tap(find.text('صور'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('رسالة عن الشغل'), findsNothing);
    expect(find.text('صورة من الرحلة'), findsNothing);
  });

  testWidgets('البحث المحلي بيحترم فلتر النوع', (tester) async {
    final repo = FakeRepository();
    await open(tester, repo);

    await tester.tap(find.text('صور'));
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'رسالة');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    // الرسالة النصية مطابقة للكلمة لكن مش من النوع المختار.
    expect(find.text('رسالة عن الشغل'), findsNothing);
  });
}
