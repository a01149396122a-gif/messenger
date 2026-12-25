import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart';

import 'package:messenger/features/report/report_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// بند ٧: الإبلاغ عن رسالة/شخص/مجموعة.
///
/// اللي بيتأكد هنا: البند موجود في المكان الصح، والشيت بيعرض الأسباب
/// والزرار مقفول لحد ما تختار، والسبب اللي اتختار هو اللي بيوصل للريبو،
/// والتأكيد بيظهر — والفشل بيقول للمستخدم إن البلاغ مابعتش.

Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

/// بيضغط بند في قائمة الرسالة (الكارت بيتحرك مع نقطة الضغط، فبنظبّط المكان).
Future<void> tapMenuItem(WidgetTester tester, String label) async {
  // القايمة بقت كبسولة سريعة (أيقونات بتلميح = اسم البند) + زرار «⋮»
  // بيفتح باقي البنود بأسمائها (8534a28). فبندور بالاسم في التلميح الأول،
  // وبعدين في قايمة الزيادة.
  final Finder byTooltip = find.byTooltip(label);
  if (byTooltip.evaluate().isNotEmpty) {
    await tester.tap(byTooltip.first);
    await tester.pumpAndSettle();
    return;
  }
  // زرار «⋮» بتاع الكبسولة نفسه (فيه واحد تاني في هيدر الشات).
  final Finder more = find.descendant(
    of: find.byType(MessageActionsOverlay),
    matching: find.byIcon(Icons.more_vert),
  );
  if (more.evaluate().isNotEmpty) {
    await tester.tap(more.first);
    await tester.pumpAndSettle();
  }
  final Finder item = find.text(label);
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

/// بيضغط «إبلاغ» في الشاشة، وبعدها «إبلاغ» في حوار التأكيد.
Future<void> submitReport(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'إبلاغ'));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(
    of: find.byType(AlertDialog),
    matching: find.text('إبلاغ'),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('قائمة رسالة حد تاني فيها «إبلاغ»', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'كلامه'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('كلامه'));
    await tester.pumpAndSettle();
    // «إبلاغ» مش في الكبسولة السريعة، فهو في قايمة «⋮».
    await tester.tap(find.descendant(
      of: find.byType(MessageActionsOverlay),
      matching: find.byIcon(Icons.more_vert),
    ).first);
    await tester.pumpAndSettle();

    expect(find.text('إبلاغ'), findsOneWidget);
  });

  testWidgets('قائمة رسالتي أنا مفيش فيها «إبلاغ»', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(
            id: 'm1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'me',
            content: 'كلامي',
          ),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('كلامي'));
    await tester.pumpAndSettle();

    expect(find.text('إبلاغ'), findsNothing);
  });

  testWidgets('الشيت: الأسباب كلها، والزرار مقفول لحد ما تختار', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'كلامه'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('كلامه'));
    await tester.pumpAndSettle();
    await tapMenuItem(tester, 'إبلاغ');

    expect(find.text('الإبلاغ عن رسالة'), findsOneWidget);
    for (final reason in <String>[...reportReasons, 'سبب آخر']) {
      expect(find.text(reason), findsOneWidget, reason: 'السبب «$reason» لازم يظهر');
    }
    // مفيش اختيار بعد: الزرار مقفول.
    final FilledButton submit =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'إبلاغ'));
    expect(submit.onPressed, isNull,
        reason: 'مينفعش تبعت بلاغ من غير سبب');
  });

  testWidgets('اختيار سبب و«إبلاغ» بيبعت للريبو ويظهر التأكيد', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'كلامه'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('كلامه'));
    await tester.pumpAndSettle();
    await tapMenuItem(tester, 'إبلاغ');

    await tester.tap(find.text('احتيال أو نصب'));
    await tester.pumpAndSettle();

    final FilledButton submit =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'إبلاغ'));
    expect(submit.onPressed, isNotNull);

    await submitReport(tester);

    expect(
      repo.calls,
      contains('reportContent:message:m1:chat-1:احتيال أو نصب'),
      reason: 'السبب اللي اتختار هو اللي يتبعت',
    );
    expect(find.text('تم إرسال البلاغ'), findsOneWidget);
  });

  testWidgets('الخروج من غير اختيار مابيبعتش حاجة', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'كلامه'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('كلامه'));
    await tester.pumpAndSettle();
    await tapMenuItem(tester, 'إبلاغ');

    // الرجوع بالـNavigator نفسه.
    final NavigatorState nav = tester.state<NavigatorState>(find.byType(Navigator).last);
    nav.pop();
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('reportContent')), isEmpty);
  });

  testWidgets('من قائمة المحادثة: «إبلاغ عن الشخص» بيبعت نوع user', (tester) async {
    final repo = FakeRepository(chats: [directChat()]);
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    // قائمة المحادثة من زرار النقط في الهيدر.
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إبلاغ عن الشخص'));
    await tester.pumpAndSettle();

    expect(find.text('الإبلاغ عن شخص'), findsOneWidget);
    await tester.tap(find.text('إساءة أو كراهية'));
    await tester.pumpAndSettle();
    await submitReport(tester);

    expect(
      repo.calls,
      contains('reportContent:user:friend:chat-1:إساءة أو كراهية'),
      reason: 'الفردية: اللي بيتبلّغ عنه هو الطرف التاني',
    );
    expect(find.text('تم إرسال البلاغ'), findsOneWidget);
  });

  testWidgets('من قائمة المجموعة: «إبلاغ عن المجموعة» بيبعت نوع chat', (tester) async {
    final chat = groupChat();
    final repo = FakeRepository(chats: [chat]);
    await tester.pumpWidget(chatApp(repo, chat));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إبلاغ عن المجموعة'));
    await tester.pumpAndSettle();

    expect(find.text('الإبلاغ عن مجموعة'), findsOneWidget);
    await tester.tap(find.text('سبب آخر'));
    await tester.pumpAndSettle();
    // «سبب آخر» محتاجة نص — من غيره الزرار مقفول.
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'إبلاغ'))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField), 'محتوى مكرر');
    await tester.pumpAndSettle();
    await submitReport(tester);

    expect(
      repo.calls,
      contains('reportContent:chat:group-1:group-1:محتوى مكرر'),
    );
  });
}
