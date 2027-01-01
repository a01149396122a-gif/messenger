// «حذف للجميع» بيتنفّذ فورًا، مش بعد ٦ ثواني.
//
// المهلة كانت وعد في الذاكرة: reload أو قفل التطبيق في الست ثواني بيموّت
// المؤقّت، فالرسالة تفضل على السيرفر ومختفية من الشات. والاختبار بيثبت
// كمان إن الفشل بيرجّع الصف مش يسيب فراغ.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

class _FailingDeleteRepo extends FakeRepository {
  _FailingDeleteRepo({
    required super.chats,
    required super.messages,
  });

  @override
  Future<void> deleteMessage({
    required String chatId,
    required String messageId,
  }) async {
    calls.add('deleteMessage:$messageId');
    throw const SocketException('offline');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> openChat(WidgetTester tester, FakeRepository repo) async {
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

  Future<void> deleteForEveryone(WidgetTester tester) async {
    await tester.longPress(find.text('ردي أنا').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف للجميع'));
  }

  FakeRepository repo() => FakeRepository(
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

  testWidgets('نداء السيرفر بيحصل فورًا من غير مهلة ٦ ثواني',
      (WidgetTester tester) async {
    final FakeRepository r = repo();
    await openChat(tester, r);
    await deleteForEveryone(tester);
    // نص ثانية بس: أقل بكتير من مهلة التراجع القديمة.
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      r.calls.where((String c) => c == 'deleteMessage:m2'),
      isNotEmpty,
      reason: 'الحذف بيتنفّذ على طول — مفيش وعد في الذاكرة',
    );
    await tester.pumpAndSettle();
    // **الصف بيفضل في مكانه كـtombstone** — مش فراغ ومش اختفاء.
    expect(find.text('ردي أنا'), findsNothing,
        reason: 'محتوى الرسالة المحذوفة بيتشال');
    expect(find.text('تم حذف هذه الرسالة'), findsWidgets,
        reason: 'الصف يفضل ظاهر في مكانه زي واتساب');
  });

  testWidgets('فشل الحذف بيرجّع الصف مش بيسيب فراغ', (WidgetTester tester) async {
    final _FailingDeleteRepo r = _FailingDeleteRepo(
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
    await openChat(tester, r);
    await deleteForEveryone(tester);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(r.calls.where((String c) => c.startsWith('deleteMessage')), isNotEmpty);
    expect(find.text('ردي أنا'), findsWidgets,
        reason: 'الحذف فشل: الصف لازم يرجع في مكانه');
  });
}
