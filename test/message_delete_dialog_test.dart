import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الحذف: زرار السلة في شريط الأدوات كان بينفّذ «حذف عندي» على طول من غير
/// ما يسأل، وبند «حذف للجميع» في ⋮ كان بيسأل. بقى كل مسار بيفتح نفس
/// الدايلوج، وكل اختيار بيمشي على نداء السيرفر الصح.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'الرسالة الأولى'),
          message(
            id: 'm2',
            chatId: 'chat-1',
            seq: 2,
            senderId: 'me',
            content: 'ردي أنا',
            createdAt: DateTime.now(),
          ),
        ],
      },
    );
  });

  Future<void> openChat(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }
  }

  /// يدوس زرار السلة في شريط الأدوات (الأيقونة المميزة للحذف).
  Future<void> tapTrash(WidgetTester tester, String text,
      {required IconData icon}) async {
    await tester.longPress(find.text(text).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(icon));
    await tester.pumpAndSettle();
  }

  testWidgets('زرار السلة بيسأل الأول: مفيش حذف قبل الاختيار',
      (WidgetTester tester) async {
    await openChat(tester);
    await tapTrash(tester, 'ردي أنا', icon: Icons.delete_sweep_outlined);

    expect(find.text('حذف الرسالة'), findsOneWidget);
    expect(find.text('حذف عندي'), findsOneWidget);
    expect(find.text('حذف للجميع'), findsOneWidget);
    expect(
      repo.calls.where((String c) => c.startsWith('delete')),
      isEmpty,
      reason: 'مجرد فتح الدايلوج مايحذفش حاجة',
    );
    await tester.pump(const Duration(seconds: 91));
  });

  testWidgets('«حذف عندي» بيمشي على deleteMyMessages',
      (WidgetTester tester) async {
    await openChat(tester);
    await tapTrash(tester, 'ردي أنا', icon: Icons.delete_sweep_outlined);
    await tester.tap(find.byKey(const Key('delete_for_me')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('deleteMyMessages:1'));
    expect(repo.calls.where((String c) => c.startsWith('deleteMessage:')),
        isEmpty, reason: '«عندي» مايمسحش للجميع');
    await tester.pump(const Duration(seconds: 91));
  });

  testWidgets('«حذف للجميع» بيمشي على deleteMessage',
      (WidgetTester tester) async {
    await openChat(tester);
    await tapTrash(tester, 'ردي أنا', icon: Icons.delete_sweep_outlined);
    await tester.tap(find.byKey(const Key('delete_for_everyone')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('deleteMessage:m2'));
    expect(repo.calls.where((String c) => c.startsWith('deleteMyMessages')),
        isEmpty);
    await tester.pump(const Duration(seconds: 91));
  });

  testWidgets('رسالة الطرف التاني: «حذف للجميع» مش موجودة في الدايلوج',
      (WidgetTester tester) async {
    await openChat(tester);
    await tapTrash(tester, 'الرسالة الأولى', icon: Icons.delete_outline);

    expect(find.text('حذف الرسالة'), findsOneWidget);
    expect(find.text('حذف عندي'), findsOneWidget);
    expect(find.text('حذف للجميع'), findsNothing,
        reason: 'رسالة مش بتاعتي في محادثة فردية: الاختيار يختفي مش يفشل');
    await tester.pump(const Duration(seconds: 91));
  });
}
