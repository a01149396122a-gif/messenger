import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// الريبو ده بيرجّع رسايل أقدم لما الشاشة تطلب، عشان نتأكد إن السحب لفوق
/// بيجيب اللي قبل بدل ما يقف عند أول صفحة.
class _PagedRepository extends FakeRepository {
  _PagedRepository({required super.chats, required super.messages});

  int olderCalls = 0;

  @override
  Future<List<ChatMessage>> loadOlder({
    required String chatId,
    required int beforeSeq,
    int limit = 50,
  }) async {
    olderCalls++;
    calls.add('loadOlder');
    if (beforeSeq <= 1) return <ChatMessage>[];
    final first = (beforeSeq - 3).clamp(1, beforeSeq - 1);
    return <ChatMessage>[
      for (var seq = first; seq < beforeSeq; seq++)
        ChatMessage(
          id: 'old-$seq',
          chatId: chatId,
          seq: seq,
          senderId: 'friend',
          content: 'رسالة قديمة $seq',
          createdAt: DateTime(2026, 12, 19, 9).add(Duration(minutes: seq)),
        ),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<_PagedRepository> pumpChat(
    WidgetTester tester, {
    required bool enterSends,
    int messageCount = 6,
  }) async {
    final repo = _PagedRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          // البداية من 100 عشان يبقى فيه رسايل أقدم تتحمّل.
          for (var seq = 100; seq < 100 + messageCount; seq++)
            ChatMessage(
              id: 'm$seq',
              chatId: 'chat-1',
              seq: seq,
              senderId: seq.isEven ? 'me' : 'friend',
              content: 'رسالة رقم $seq',
              createdAt: DateTime(2026, 12, 20, 10).add(Duration(minutes: seq)),
            ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: ChatScreen(
        repository: repo,
        me: repo.me,
        chat: directChat(),
        enterSends: enterSends,
      ),
    ));
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('Enter بيبعت وShift+Enter بيكتب سطر جديد', (tester) async {
    final repo = await pumpChat(tester, enterSends: true);

    await tester.enterText(find.byType(TextField).first, 'سطر أول');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      repo.calls.any((c) => c.startsWith('sendMessage:سطر أول')),
      isTrue,
      reason: 'Enter لازم يبعت الرسالة',
    );

    // Shift+Enter: سطر جديد، مفيش إرسال.
    final before = repo.calls.where((c) => c.startsWith('sendMessage')).length;
    await tester.enterText(find.byType(TextField).first, 'سطر أول');
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    final after = repo.calls.where((c) => c.startsWith('sendMessage')).length;
    expect(after, before, reason: 'Shift+Enter ميبعتش');
    // إدخال السطر الجديد نفسه شغل المنصة (المتصفح/الكيبورد)، اللي علينا
    // إننا مانبعتش. النص بيفضل زي ما هو في الاختبار.
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      'سطر أول',
    );
  });

  testWidgets('على الموبايل Enter ميبعتش', (tester) async {
    final repo = await pumpChat(tester, enterSends: false);
    await tester.enterText(find.byType(TextField).first, 'سطر أول');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(repo.calls.any((c) => c.startsWith('sendMessage')), isFalse);
  });

  testWidgets('السحب لفوق بيجيب الرسايل الأقدم', (tester) async {
    final repo = await pumpChat(tester, enterSends: false, messageCount: 40);
    expect(repo.olderCalls, 0);

    // القايمة معكوسة: آخر الشاشة = أقدم الرسايل. بنروح لآخر المدى
    // مباشرة بدل سحب طويل ممكن يقف قبل الحافة.
    final listFinder = find.byType(ListView).first;
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: listFinder, matching: find.byType(Scrollable)),
    );
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(repo.olderCalls, greaterThan(0),
        reason: 'الوصول لأول المحادثة لازم يطلب الأقدم');

    // بعد ما الأقدم اتضاف، بنرجع لآخر المدى تاني: أقدم رسالة في الدفعة
    // الجديدة لازم تبقى معروضة (القايمة lazy، اللي برّه الشاشة مش مبني).
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('رسالة قديمة 97'), findsWidgets);
  });
}
