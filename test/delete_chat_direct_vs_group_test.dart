// «حذف الدردشة» في الفردي مقابل المجموعة.
//
// `delete_chat` على السيرفر للمالك في المجموعات بس (`patch_145`). الفردي كان
// بيستدعيها برضه، فالسيرفر يرد «العملية دي للمجموعات بس» والديالوج اللي
// وعد بحذف عند الطرفين يفشل. الفردي بقى `clear_chat` + أرشفة، والمجموعة
// زي ما هي.
//
// التست بيقيس **النداءات اللي وصلت للـrepository** — مش نص على الشاشة —
// عشان يثبت إن الإصلاح على المسار الصح مش على نتيجة فاضية.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Future<FakeRepository> _open(WidgetTester tester, ChatSummary chat) async {
  tester.view.physicalSize = const Size(412, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{
      chat.id: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          chatId: chat.id,
          seq: 5,
          senderId: 'friend',
          content: 'أهلاً',
          type: 'text',
          createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
        ),
      ],
    },
  );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: ChatScreen(repository: repo, me: repo.me, chat: chat),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('خيارات المحادثة'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey<String>('chat_menu_deleteChat')));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('الفردي: مسح عندي + أرشفة، ومش بينادي delete_chat',
      (tester) async {
    final chat = directChat(seq: 5);
    final repo = await _open(tester, chat);

    // الديالوج بيقول الحقيقة، مش «عند الطرف التاني».
    expect(find.text('حذف الدردشة؟'), findsOneWidget);
    expect(
      find.textContaining('من عندك انت بس'),
      findsOneWidget,
      reason: 'الفردي مش بيتمسح عند الطرف التاني — النص لازم يقول كده',
    );

    await tester.tap(find.widgetWithText(TextButton, 'حذف'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('deleteChatForMe:${chat.id}'),
        reason: 'مسح عندي + إخفاء من قايمتي — مش أرشفة');
    expect(repo.calls.where((String c) => c.startsWith('setChatArchived:')),
        isEmpty,
        reason: 'الأرشفة حاجة تانية: المحادثة كانت بتظهر في «المؤرشفة»');
    expect(
      repo.calls.where((String c) => c == 'deleteChat:${chat.id}'),
      isEmpty,
      reason: 'delete_chat للمجموعات بس — نداؤها في الفردي بيرجع خطأ',
    );
  });

  testWidgets('المجموعة: من عندي بس، ومش delete_chat', (tester) async {
    final chat = groupChat();
    final repo = await _open(tester, chat);

    expect(find.text('حذف الدردشة؟'), findsOneWidget);
    // الديالوج ما بيوعدش بحذف عند الطرف التاني: أنا لسه عضو.
    expect(find.textContaining('من عندك انت بس'), findsOneWidget);
    expect(find.textContaining('وعند الطرف التاني'), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, 'حذف'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('deleteChatForMe:${chat.id}'));
    expect(
      repo.calls.where((String c) => c == 'deleteChat:${chat.id}'),
      isEmpty,
      reason: 'delete_chat للمالك وبيحذف للجميع — مش وظيفة البند ده',
    );
  });
}
