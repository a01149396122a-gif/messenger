// الشيت: نفصل انتقال الشيت نفسه عن أي حاجة جواه بتفضل تجدول فريمات.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

Future<void> _open(WidgetTester tester) async {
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
          content: 'أهلاً',
          type: 'text',
          createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
        ),
      ],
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
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('انتقال الشيت مقابل اللي جواه', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('مرفقات'));
    // أول فريم بيرسم الشيت.
    await tester.pump();
    double? lastTop;
    var settleFrame = -1;
    var stillScheduling = 0;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final sheet = find.text('إرفاق');
      if (sheet.evaluate().isEmpty) continue;
      final top = tester.getTopLeft(sheet.first).dy;
      if (lastTop != null && (top - lastTop).abs() < 0.5 && settleFrame < 0) {
        settleFrame = i;
      }
      lastTop = top;
      if (settleFrame >= 0 && tester.binding.hasScheduledFrame) stillScheduling++;
    }
    // ignore: avoid_print
    print('SH|open|content-stable-frame=$settleFrame|ms=${settleFrame * 16}'
        '|frames-after-stable=$stillScheduling|lastTop=$lastTop');
    // ignore: avoid_print
    print('SH|after|hasScheduledFrame=${tester.binding.hasScheduledFrame}');
    // قفل الشيت وقياسه.
    await tester.tap(find.text('ملف'));
    await tester.pump();
    var closeFrame = -1;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (find.text('إرفاق').evaluate().isEmpty) {
        closeFrame = i;
        break;
      }
    }
    // ignore: avoid_print
    print('SH|close|gone-frame=$closeFrame|ms=${closeFrame * 16}');
  });
}
