// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// بيبني شاشة الشات الحقيقية على ريبو في الذاكرة (نفس هارنس chat_flow_test).
Widget _chatApp(FakeRepository repo, {String chatId = 'chat-1'}) => MaterialApp(
      theme: ThemeData.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat(id: chatId)),
    );

List<ChatMessage> _range({
  required String chatId,
  required int from,
  required int to,
}) =>
    <ChatMessage>[
      for (var seq = from; seq <= to; seq++)
        message(id: 'm$seq', chatId: chatId, seq: seq, content: 'رسالة $seq'),
    ];

/// الرسائل المحمّلة في الشاشة. الـState خاص، فبنوصله بالـdynamic بدل ما
/// نوسّع الـAPI العام للشاشة عشان تست.
List<ChatMessage> _loaded(WidgetTester tester) {
  final state = tester.state<State<ChatScreen>>(find.byType(ChatScreen));
  // ignore: avoid_dynamic_calls
  return (state as dynamic).debugLoadedMessages as List<ChatMessage>;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
      'رجوع للتطبيق مع backlog أكبر من صفحة: كل الرسايل بتوصل وبترتيب seq',
      (tester) async {
    // السيرفر عنده ٢٠٠ رسالة، والمحمّل عند فتح الشات أول ٥٠ بس.
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': _range(chatId: 'chat-1', from: 1, to: 50),
      },
      serverMessages: <String, List<ChatMessage>>{
        'chat-1': _range(chatId: 'chat-1', from: 1, to: 200),
      },
    );
    await tester.pumpWidget(_chatApp(repo));
    await tester.pumpAndSettle();
    expect(_loaded(tester).length, 50);

    // المستخدم رجع للتطبيق بعد غياب.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    final loaded = _loaded(tester);
    // قبل التصليح: سحب صفحة واحدة (١٠٠) = ١٥٠ رسالة، والباقي يضيع.
    expect(loaded.length, 200);
    expect(loaded.map((m) => m.seq).toList(), <int>[
      for (var seq = 1; seq <= 200; seq++) seq,
    ]);
  });

  testWidgets('فتحة في نص القايمة بتتملّى من غير تكرار', (tester) async {
    // محمّل: ١–٥ و١٩٦–٢٠٠. الناقص ٦–١٩٥ فتحة في النص، مش طرف.
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          ..._range(chatId: 'chat-1', from: 1, to: 5),
          ..._range(chatId: 'chat-1', from: 196, to: 200),
        ],
      },
      serverMessages: <String, List<ChatMessage>>{
        'chat-1': _range(chatId: 'chat-1', from: 1, to: 200),
      },
    );
    await tester.pumpWidget(_chatApp(repo));
    await tester.pumpAndSettle();
    expect(_loaded(tester).length, 10);

    // الدورة الدورية (٣٠ ثانية): فحص الرأس + ملء الفتحات.
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    final loaded = _loaded(tester);
    final seqs = loaded.map((m) => m.seq).toList();
    // كل رسالة موجودة مرة واحدة، وبالترتيب.
    expect(seqs.length, seqs.toSet().length);
    expect(seqs, <int>[for (var seq = 1; seq <= 200; seq++) seq]);
  });

  testWidgets('الفحص الدوري بيسأل عن الرأس بس لما يكون فيه جديد',
      (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': _range(chatId: 'chat-1', from: 1, to: 20),
      },
    );
    await tester.pumpWidget(_chatApp(repo));
    await tester.pumpAndSettle();
    repo.calls.clear();

    // مفيش جديد: فحص واحد بـlimit صف واحد، ومن غير أي صفحة كاملة.
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.calls.where((c) => c.startsWith('loadNewer')).length, 1);
    expect(_loaded(tester).length, 20);
  });
}
