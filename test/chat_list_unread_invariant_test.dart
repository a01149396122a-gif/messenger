// الـinvariant: الشارة اللي على الشاشة = عدد الرسايل اللي seq بتاعها أكبر
// من lastReadSeq ومش مني.
//
// بيتشغّل على `FakeSeqBackend`: خلفية محاكية بـseq حقيقي و`unread` محسوب من
// البيانات، مش رقم مزروع. الحالات: برست، إعادة اتصال، وقراءة وسط البرست.
//
// flutter test test/chat_list_unread_invariant_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_seq_backend.dart';

ChatSummary baseChat() => const ChatSummary(
      id: 'c1',
      type: ChatType.direct,
      title: 'سارة',
      myRole: ChatRole.member,
      seq: 0,
      myLastReadSeq: 0,
      lastMessageText: 'قديمة',
      members: <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.member,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
    );

ChatMessage incoming(int seq) => ChatMessage(
      id: 'm$seq',
      chatId: 'c1',
      seq: seq,
      senderId: 'friend',
      content: 'رسالة $seq',
      type: 'text',
      createdAt: DateTime(2026, 12, 27, 19, seq % 60),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSeqBackend backend;
  late StreamController<Map<String, dynamic>> messages;
  late StreamController<String> reconnects;

  Future<void> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    backend = FakeSeqBackend(
      chats: <ChatSummary>[baseChat()],
      messages: <String, List<ChatMessage>>{'c1': <ChatMessage>[]},
    );
    backend.seed('c1', seq: 0, readSeq: 0);
    messages = StreamController<Map<String, dynamic>>.broadcast();
    reconnects = StreamController<String>.broadcast();
    addTearDown(messages.close);
    addTearDown(reconnects.close);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: backend,
        auth: AuthService(),
        me: backend.me,
        messageChanges: messages.stream,
        reconnections: reconnects.stream,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> deliver(WidgetTester tester, int seq) async {
    final ChatMessage stored = backend.deliver(incoming(seq));
    messages.add(<String, dynamic>{
      'chat_id': 'c1',
      'seq': stored.seq,
      'sender_id': stored.senderId,
      'event': 'INSERT',
    });
    // ٢٥٠ms ديبونس + قراءة الصف: لازم نستنى الدورة كاملة قبل ما نقيس.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// الشارة المعروضة: رقم عربي-هندي في الفقاعة (`Ar.number`)، والرقم
  /// المتوقع هو اللي بندور عليه — مش أول رقم في الشجرة.
  void expectBadge(WidgetTester tester, int expected, {String? reason}) {
    expect(find.text(Ar.number(expected)), findsWidgets, reason: reason);
  }

  testWidgets('برست: ١ ثم ٢ ثم ٣ — الشارة = عدد غير المقروء الحقيقي',
      (WidgetTester tester) async {
    await open(tester);
    for (final int seq in <int>[1, 2, 3]) {
      await deliver(tester, seq);
      expectBadge(tester, backend.unreadOf('c1'),
          reason: 'الشارة مختلفة عن غير المقروء الحقيقي عند seq=$seq');
    }
    expect(backend.unreadOf('c1'), 3);
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('إعادة اتصال: الشارة بتتصحح من السيرفر', (WidgetTester tester) async {
    await open(tester);
    await deliver(tester, 1);
    await deliver(tester, 2);
    // رسالتين وصلوا والسوكيت كان واقع: السيرفر عنده ٤.
    backend.deliver(incoming(3));
    backend.deliver(incoming(4));
    reconnects.add('me');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expectBadge(tester, backend.unreadOf('c1'));
    expect(backend.unreadOf('c1'), 4);
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('قراءة وسط البرست: السقف مايتعدّاش آخر رسالة موجودة',
      (WidgetTester tester) async {
    await open(tester);
    await deliver(tester, 1);
    await deliver(tester, 2);
    // المستخدم فتح الشات وقرا لحد ٢.
    await backend.markRead(chatId: 'c1', seq: 2);
    expect(backend.unreadOf('c1'), 0);
    // قراءة قديمة (seq ٩٩) مالهاش رسالة: السقف بيتقص على serverSeq.
    final int ceiling = await backend.markRead(chatId: 'c1', seq: 99);
    expect(ceiling, backend.serverSeq['c1'],
        reason: 'markRead عدّى السقف على رسالة لسه ماجتش');
    await deliver(tester, 3);
    expectBadge(tester, backend.unreadOf('c1'));
    await tester.pump(const Duration(minutes: 2));
  });
}
