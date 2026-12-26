// بصمة اللقطة: استعلام الرسايل بيطلع بالقيم الصح قبل فك الكاش، ولو البصمة
// كانت قديمة الاستعلام بيتعاد من الصفر زي الكود القديم.
//
// بيتشغل بـ: flutter test test/chat_open_hint_test.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// بيسجّل كل نداء مزامنة بمعاملاته: (afterSeq, afterRevision).
class _RecordingRepository extends FakeRepository {
  _RecordingRepository({
    super.chats,
    super.messages,
  });

  final List<(int, int)> watches = <(int, int)>[];

  @override
  Stream<List<ChatMessage>> watchMessages(
    String chatId, {
    int limit = 30,
    int afterSeq = 0,
    int afterRevision = 0,
  }) {
    watches.add((afterSeq, afterRevision));
    return super.watchMessages(
      chatId,
      limit: limit,
      afterSeq: afterSeq,
      afterRevision: afterRevision,
    );
  }
}

Widget _app(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'me';
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
  });

  testWidgets('البصمة: المزامنة بتطلع بأعلى seq والـrevision قبل الفك',
      (tester) async {
    final store = LocalMessageStore();
    await store.save(
      'chat-1',
      <ChatMessage>[
        message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'قديمة'),
        message(id: 'm7', chatId: 'chat-1', seq: 7, content: 'أحدث'),
      ],
      revision: 42,
    );
    // في التطبيق الاتنين بيتكتبوا مع بعض (CacheSaveGuard): اللقطة وبعدها
    // الـrevision.
    await store.saveRevision('chat-1', 42);

    // الكاش بقى فيه رسالة أحدث (٨) من اللي البصمة شايفاها (٧): لو
    // الاستعلام طلع بعد الفك كان هيبقى (8، 42). اللي بيطلع (7، 42) يعني
    // إنه طلع من البصمة قبل الفك — وده اللي بنقيسه هنا.
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('msgs_v2_me_chat-1')!;
    final list = jsonDecode(raw) as List<dynamic>;
    list.add(message(id: 'm8', chatId: 'chat-1', seq: 8, content: 'أجدد')
        .toLocalJson());
    await prefs.setString('msgs_v2_me_chat-1', jsonEncode(list));

    final repo = _RecordingRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm7', chatId: 'chat-1', seq: 7, content: 'أحدث'),
        ],
      },
    );

    await tester.pumpWidget(_app(repo, directChat()));
    await tester.pumpAndSettle();

    expect(repo.watches, hasLength(1),
        reason: 'الاستعلام اتعاد رغم إن البصمة سليمة');
    expect(repo.watches.single, (7, 42),
        reason: 'الاستعلام ماطلعش من البصمة قبل الفك');
    // والرسايل المحفوظة بان
    expect(find.textContaining('قديمة'), findsOneWidget);
  });

  testWidgets('بصمة قديمة (اللقطة كلها مخفية): استعلام تاني من الصفر',
      (tester) async {
    final store = LocalMessageStore();
    await store.save(
      'chat-1',
      <ChatMessage>[
        message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'اتخفت بعدين'),
      ],
      revision: 42,
    );
    // في التطبيق الاتنين بيتكتبوا مع بعض (CacheSaveGuard): اللقطة وبعدها
    // الـrevision.
    await store.saveRevision('chat-1', 42);
    // الإخفاء حصل بعد الحفظ: اللقطة لسه شايلاها والبصمة بتقول فيها رسالة.
    await store.addHidden('chat-1', <String>['m1']);

    final repo = _RecordingRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm9', chatId: 'chat-1', seq: 9, content: 'من السيرفر'),
        ],
      },
    );

    await tester.pumpWidget(_app(repo, directChat()));
    await tester.pumpAndSettle();

    expect(repo.watches, hasLength(2),
        reason: 'مفيش إعادة استعلام بعد ما الفك طلع فاضي');
    expect(repo.watches.first, (1, 42), reason: 'الاستعلام الأول مش من البصمة');
    expect(repo.watches.last, (0, 0),
        reason: 'الإعادة مش من الصفر — الشات ممكن يفضل فاضي للأبد');
    // الرسالة المخفية ما رجعتش، واللي من السيرفر بان.
    expect(find.textContaining('اتخفت بعدين'), findsNothing);
    expect(find.textContaining('من السيرفر'), findsOneWidget);
  });

  testWidgets('مفيش بصمة (كاش قديم): نفس مسار الكود القديم',
      (tester) async {
    // لقطة مكتوبة بأيدينا من غير بصمة — زي كاش اتكتب ببيلد قديم.
    final store = LocalMessageStore();
    await store.save(
      'chat-1',
      <ChatMessage>[
        message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'قديمة'),
      ],
      revision: 42,
    );
    // في التطبيق الاتنين بيتكتبوا مع بعض (CacheSaveGuard): اللقطة وبعدها
    // الـrevision.
    await store.saveRevision('chat-1', 42);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('hint_v1_me_chat-1');

    final repo = _RecordingRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'قديمة'),
        ],
      },
    );

    await tester.pumpWidget(_app(repo, directChat()));
    await tester.pumpAndSettle();

    expect(repo.watches, hasLength(1));
    expect(repo.watches.single, (1, 42),
        reason: 'من غير بصمة لازم يبدأ من آخر رسالة في الكاش');
    expect(find.textContaining('قديمة'), findsOneWidget);
  });
}
