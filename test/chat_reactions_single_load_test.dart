// ردود الفعل في فتح الشات: طلب واحد للرسايل اللي على الشاشة، وبعده طلب
// للرسايل الجديدة بس — مش نفس الرسالة مرتين.
//
// القياس: الفتح بيجيب أول صفحة رسايل، الشغل المؤجّل بيطلب ردود فعل الصفحة
// دي، وبعدها الصفحة التانية بتوصل والطلب الأول لسه شغال. قبل التعديل الطلب
// التاني كان بيسأل عن كل الرسايل تاني (اللي اتحمّل منها والجديد)، والاتنين
// كانوا شغالين في نفس الوقت على نفس الاتصال.
//
// بيتشغل بـ: flutter test test/chat_reactions_single_load_test.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget _app(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

ChatMessage _m(int seq) => message(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      content: 'رسالة $seq',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('ردود الفعل بتتطلب مرة واحدة لكل رسالة عند الفتح',
      (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    // أول طلب ردود فعل بيتعلّق عن قصد: ده اللي بيخلّي الصفحة التانية توصل
    // وهو لسه شغال — نفس اللي بيحصل على الويب.
    final gate = Completer<void>();
    repo.secondaryGate = gate;
    final live = StreamController<List<ChatMessage>>.broadcast();
    repo.watchController = live;
    addTearDown(live.close);

    await tester.pumpWidget(_app(repo, directChat()));
    await tester.pump();

    // الصفحة الأولى: ٣ رسايل.
    live.add(<ChatMessage>[_m(1), _m(2), _m(3)]);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    // الصفحة التانية (المزامنة) وصلت وطلب الردود لسه ما ردّش.
    live.add(<ChatMessage>[_m(1), _m(2), _m(3), _m(4), _m(5), _m(6)]);
    await tester.pump(const Duration(milliseconds: 500));

    gate.complete();
    await tester.pumpAndSettle();

    final List<String> asked =
        repo.reactionIdSets.expand((List<String> s) => s).toList();
    debugPrint('REACTIONS_CALLS=${repo.reactionIdSets.length} '
        'IDS=${repo.reactionIdSets.map((List<String> s) => s.length).toList()}');
    expect(tester.takeException(), isNull);

    expect(asked.toSet().length, asked.length,
        reason: 'نفس الرسالة اتسأل عن ردود فعلها مرتين: $asked');
    expect(repo.reactionIdSets.length, lessThanOrEqualTo(2),
        reason: 'الردود اتطلبت ${repo.reactionIdSets.length} مرة في فتح واحد');
  });

  testWidgets('ردود الفعل بتتسأل عن آخر ٣٠ رسالة بس', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat(seq: 40)],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[for (int i = 1; i <= 40; i++) _m(i)],
      },
    );
    await tester.pumpWidget(_app(repo, directChat(seq: 40)));
    await tester.pumpAndSettle();

    expect(repo.reactionIdSets, isNotEmpty, reason: 'مفيش طلب ردود فعل خالص');
    for (final List<String> set in repo.reactionIdSets) {
      expect(set.length, lessThanOrEqualTo(30),
          reason: 'طلب فيه ${set.length} معرّف — الشاشة بتعرض أقل من كده');
    }
    final Set<String> asked =
        repo.reactionIdSets.expand((List<String> s) => s).toSet();
    expect(asked.length, lessThanOrEqualTo(30),
        reason: 'اتسأل عن ${asked.length} رسالة في فتح واحد');
    expect(tester.takeException(), isNull);
  });

  testWidgets('الرسالة اللي بعتها مالهاش طلب ردود فعل', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[_m(1)],
      },
    );
    await tester.pumpWidget(_app(repo, directChat()));
    await tester.pumpAndSettle();

    final int before = repo.reactionIdSets.length;
    expect(before, greaterThan(0), reason: 'الفتح نفسه ما طلبش ردود فعل');

    await tester.enterText(find.byType(TextField).first, 'جديدة');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();

    expect(repo.calls.where((String c) => c.startsWith('sendMessage:')).length, 1,
        reason: 'الإرسال نفسه ما اتنفذش');
    expect(repo.reactionIdSets.length, before,
        reason: 'رسالة جديدة مالهاش ردود فعل، فمفيش طلب يتعمل عنها');
    expect(tester.takeException(), isNull);
  });
}
