import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// شريط أكشن الرسالة زي واتساب + الفيكسز التلاتة (حذف للجميع، تأكيد، رد خاص).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    repo = FakeRepository(
      chats: <ChatSummary>[directChat(), groupChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'الرسالة الأولى'),
          message(
              id: 'm2',
              chatId: 'chat-1',
              seq: 2,
              senderId: 'me',
              content: 'ردي أنا',
              createdAt: DateTime.now()),
        ],
        'group-1': <ChatMessage>[
          message(id: 'g1', chatId: 'group-1', seq: 1, content: 'رسالة سارة'),
        ],
      },
    );
  });

  Future<void> openChat(
    WidgetTester tester, {
    ChatSummary? chat,
    Size size = const Size(412, 915),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(
          repository: repo, me: repo.me, chat: chat ?? directChat()),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester, String text) async {
    await tester.longPress(find.text(text).first);
    await tester.pumpAndSettle();
  }

  Future<void> openOverflow(WidgetTester tester) async {
    await tester.tap(find.byTooltip('المزيد'));
    await tester.pumpAndSettle();
  }

  testWidgets('الضغط المطول بيفتح شريط + كبسولة، مش كارت', (tester) async {
    await openChat(tester);
    await openMenu(tester, 'الرسالة الأولى');
    expect(find.byType(MessageActionsOverlay), findsOneWidget);
    // الشريط: أيقونات بس (رد، نسخ، نجمة، حذف/حذف عندي، تحديد، تحويل) + ⋮.
    expect(find.byTooltip('رد على الرسالة'), findsOneWidget);
    expect(find.byTooltip('انسخ النص'), findsOneWidget);
    expect(find.byTooltip('المزيد'), findsOneWidget);
    // الكبسولة: ٦ إيموجي + زر «+».
    expect(find.text('❤️'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
  });

  testWidgets('الكبسولة: إيموجي بيحط التفاعل', (tester) async {
    await openChat(tester);
    await openMenu(tester, 'الرسالة الأولى');
    await tester.tap(find.text('❤️'));
    await tester.pumpAndSettle();
    expect(repo.calls.any((String c) => c.startsWith('toggleReaction:')), isTrue);
  });

  testWidgets('«+» بيفتح منتقي إيموجي فيه بحث وبيختار', (tester) async {
    await openChat(tester);
    await openMenu(tester, 'الرسالة الأولى');
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('دوّر على إيموجي'), findsOneWidget, reason: 'المنتقي مش فتح');
    await tester.enterText(find.byType(TextField).last, 'قهوة');
    await tester.pumpAndSettle();
    expect(find.text('☕'), findsOneWidget, reason: 'البحث مش شغال');
    await tester.tap(find.text('☕'));
    await tester.pumpAndSettle();
    expect(repo.calls.any((String c) => c.startsWith('toggleReaction:')), isTrue,
        reason: 'الاختيار من المنتقي مش بيوصل');
  });

  testWidgets('⋮ فيه البنود اللي مش في الشريط', (tester) async {
    await openChat(tester, chat: groupChat());
    await openMenu(tester, 'رسالة سارة');
    await openOverflow(tester);
    expect(find.text('رد خاص'), findsOneWidget);
    expect(find.text('إبلاغ'), findsOneWidget);
    expect(find.text('حذف عندي'), findsOneWidget);
  });

  testWidgets('رد خاص: بيفتح محادثة فردية ومفيش رسالة في الجروب',
      (tester) async {
    // «رد خاص» زي واتساب: بيطلع من الجروب لمحادثة فردية مع صاحب الرسالة.
    // قبل كده كان بيبعت رسالة في الجروب بعلامة `private_to` السيرفر
    // مابيعرفهاش — يعني اللي بعتها فاكرها خاصة وهي وصلت للكل.
    repo.extraChats['chat-new'] = directChat();
    await openChat(tester, chat: groupChat());
    await openMenu(tester, 'رسالة سارة');
    await openOverflow(tester);
    await tester.tap(find.text('رد خاص').last);
    await tester.pumpAndSettle();

    expect(repo.calls, contains('createDirectChat:friend'),
        reason: 'المحادثة الفردية لازم تتعمل/تتفتح مع صاحب الرسالة');
    expect(find.byTooltip('إلغاء الرد'), findsOneWidget,
        reason: 'الرد لازم يبدأ على الرسالة الأصلية');
    // **مفيش أي حاجة اتبعتت في الجروب** — ده كان عيب الخصوصية.
    expect(repo.sent, isEmpty, reason: 'مفيش رسالة اتبعتت في الجروب');
  });

  testWidgets('فردية: مفيش «حذف للجميع» على رسالة الطرف التاني', (tester) async {
    await openChat(tester);
    await openMenu(tester, 'الرسالة الأولى');
    expect(find.byTooltip('حذف للجميع'), findsNothing);
    expect(find.byTooltip('حذف عندي'), findsOneWidget);
  });

  testWidgets('جروب ومشرف: «حذف للجميع» في الشريط', (tester) async {
    await openChat(tester, chat: groupChat());
    await openMenu(tester, 'رسالة سارة');
    expect(find.byTooltip('حذف للجميع'), findsOneWidget);
  });

  testWidgets('حذف للجميع: تأكيد، والإلغاء مابيبعتش', (tester) async {
    await openChat(tester);
    await openMenu(tester, 'ردي أنا');
    await tester.tap(find.byTooltip('حذف للجميع'));
    await tester.pumpAndSettle();
    // الديالوج اتغيّر: عنوانه «حذف الرسالة» و«حذف للجميع» بقى ListTile بمفتاح ثابت
    // (chat_screen.dart:4769-4776) — النص بقى هو نفسه بتاع البند.
    expect(find.byKey(const Key('delete_for_everyone')), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 7));
    expect(repo.calls.any((String c) => c.startsWith('deleteMessage:')), isFalse);
  });

  testWidgets('حذف للجميع: التأكيد بيحذف', (tester) async {
    await openChat(tester);
    await openMenu(tester, 'ردي أنا');
    await tester.tap(find.byTooltip('حذف للجميع'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_for_everyone')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(repo.calls.any((String c) => c.startsWith('deleteMessage:m2')), isTrue);
  });

  for (final List<Object> c in <List<Object>>[
    <Object>['412', const Size(412, 915), 1.0],
    <Object>['360', const Size(360, 800), 1.0],
    <Object>['320@1.3', const Size(320, 640), 1.3],
  ]) {
    testWidgets('الشريط والكبسولة على ${c[0]}', (tester) async {
      await openChat(tester, size: c[1] as Size, scale: c[2] as double);
      await openMenu(tester, 'الرسالة الأولى');
      final Size screen = c[1] as Size;
      final Rect bar = tester.getRect(find.byTooltip('المزيد'));
      expect(bar.top >= 0 && bar.bottom <= screen.height, isTrue);
      expect(find.text('❤️'), findsOneWidget, reason: 'الكبسولة مش ظاهرة');
      expect(find.byTooltip('رد على الرسالة'), findsOneWidget);
    });
  }

  testWidgets('رد من الشريط بيفتح شريط الرد', (tester) async {
    await openChat(tester);
    await openMenu(tester, 'الرسالة الأولى');
    await tester.tap(find.byTooltip('رد على الرسالة'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('إلغاء الرد'), findsOneWidget);
  });
}
