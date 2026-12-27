// الكاش المحلي بيحترم `cleared_seq` و`chats.seq` و`hidden_v1` وقت القراءة.
//
// العيب اللي كان: التطبيق بيرسم من `msgs_v2` زي ما هو. كاش فيه ٢٠٠ رسالة
// لمحادثة السيرفر بيقول آخرها ١٧، ومحادثة اتمسحت من جهاز تاني — الشاشة
// بتعرض الرسايل القديمة، والقايمة بتقول «ابدأ الكلام».
//
// **الاختبار ده «جلسة جديدة من الكاش»**: الكاش بيتزرع بالرسايل قبل ما
// الشاشة تتبني، والشاشة بتتبني من الأول. reload مش كفاية لأنه بيعيد
// الرسم من نفس الكاش اللي فيه العيب.
//
// بيتشغل بـ: flutter test test/cleared_cache_filter_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatSummary _chat({required int seq}) => ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: 'QA Test B',
      myRole: ChatRole.owner,
      seq: seq,
      lastMessageAt: DateTime(2026, 12, 20, 10, 0),
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
    );

List<ChatMessage> _range(int from, int to) => <ChatMessage>[
      for (var i = from; i <= to; i++)
        message(
          id: 'm$i',
          chatId: 'chat-1',
          seq: i,
          content: 'رسالة $i',
          createdAt: DateTime(2026, 12, 20, 10, 0).add(Duration(minutes: i)),
        ),
    ];

Future<void> _open(WidgetTester tester, FakeRepository repo, ChatSummary chat,
    {int serverSeq = 0, int cleared = 0}) async {
  repo.serverChatSeq = serverSeq;
  repo.clearedSeq = cleared;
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
    home: ChatScreen(repository: repo, me: repo.me, chat: chat),
  ));
  // إطارات معدودة بدل pumpAndSettle: شاشة الشات فيها سبينر ومؤقتات دورية،
  // وpumpAndSettle بيستنى للأبد على أنيميشن مابيخلصش.
  // ٦ ثواني: كفاية لإنهاء أول رسم + مهلة حفظ الكاش (٢ ثانية) بعد
  // تنضيف الرسايل اللي السيرفر شايفها.
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  final Finder hint = find.text('فهمت');
  if (hint.evaluate().isNotEmpty) {
    await tester.tap(hint.first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }
}

/// سيرفر مش متاح: الفلتر المحلي هو الأمل الوحيد.
class _OfflineRepo extends FakeRepository {
  _OfflineRepo({super.chats, super.messages});

  @override
  Future<int> fetchClearedSeq(String chatId) async => throw Exception('offline');

  @override
  Future<int> fetchChatSeq(String chatId) async => throw Exception('offline');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'me';
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
  });

  testWidgets('كاش ٢٠٠ رسالة والسيرفر بيقول ١٧ وممسوح: الشاشة فاضية',
      (tester) async {
    // الحالة اللي اتشافت في المتصفح بالحرف: msgs_v2 فيه ١..٢٠٠،
    // chats.seq = 17، cleared_seq = 17.
    final store = LocalMessageStore();
    // `save` لفوق ٤٠ رسالة بيفك/يلم على isolate تاني (`compute`)، والـawait
    // عليه جوه testWidgets بيعلّق لأن الساعة المزيفة مابتحركش الـisolate.
    await tester.runAsync(() => store.save('chat-1', _range(1, 200)));

    final repo = FakeRepository(
      chats: <ChatSummary>[_chat(seq: 17)],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );

    await _open(tester, repo, _chat(seq: 17), serverSeq: 17, cleared: 17);

    expect(find.textContaining('رسالة '), findsNothing,
        reason: 'الكاش أقدم/أكبر من السيرفر وممسوح — مفيش رسالة تترسم');
    // الكاش اتنضّف كمان مش بس اتخفي على الشاشة.
    final kept = await tester.runAsync(() => store.load('chat-1'));
    expect(kept ?? const <ChatMessage>[], isEmpty,
        reason: 'الكاش المحلي لازم يتنضّف بعد الفلترة');
  });

  testWidgets('مسح لحد ١٧ في كاش ٢٠: بيسيب ١٨..٢٠ بس', (tester) async {
    final store = LocalMessageStore();
    await tester.runAsync(() => store.save('chat-1', _range(1, 20)));

    final repo = FakeRepository(
      chats: <ChatSummary>[_chat(seq: 20)],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );

    await _open(tester, repo, _chat(seq: 20), serverSeq: 20, cleared: 17);

    expect(find.textContaining('رسالة 20'), findsOneWidget);
    expect(find.textContaining('رسالة 18'), findsOneWidget);
    expect(find.textContaining('رسالة 17'), findsNothing,
        reason: 'الرسالة 17 تحت cleared_seq');
    expect(find.textContaining('رسالة 5'), findsNothing);
  });

  testWidgets('رسالة مخفية («حذف عندي») ما ترجعش من الكاش', (tester) async {
    final store = LocalMessageStore();
    await tester.runAsync(() async {
      await store.save('chat-1', _range(1, 5));
      await store.addHidden('chat-1', <String>['m3']);
    });

    final repo = FakeRepository(
      chats: <ChatSummary>[_chat(seq: 5)],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );

    await _open(tester, repo, _chat(seq: 5), serverSeq: 5);

    expect(find.textContaining('رسالة 3'), findsNothing);
    expect(find.textContaining('رسالة 4'), findsOneWidget);
  });

  testWidgets('كاش أكبر من السيرفر من غير مسح: بيسيب لحد سقف السيرفر',
      (tester) async {
    // رسايل اتمسحت على السيرفر (حذف للجميع/منتهية) والسيرفر آخرها ٣.
    final store = LocalMessageStore();
    await tester.runAsync(() => store.save('chat-1', _range(1, 10)));

    final repo = FakeRepository(
      chats: <ChatSummary>[_chat(seq: 3)],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );

    await _open(tester, repo, _chat(seq: 3), serverSeq: 3);

    expect(find.textContaining('رسالة 10'), findsNothing);
    expect(find.textContaining('رسالة 4'), findsNothing);
    expect(find.textContaining('رسالة 3'), findsOneWidget);
  });

  testWidgets('الشبكة مقطوعة: الفلتر المحلي لوحده بيشيل الممسوح', (tester) async {
    final store = LocalMessageStore();
    await tester.runAsync(() async {
      await store.save('chat-1', _range(1, 20));
      // المسح حصل قبل كده على الجهاز ده: الرقم محفوظ محليًا.
      await store.saveClearedSeq('chat-1', 17);
    });

    final repo = _OfflineRepo(
      chats: <ChatSummary>[_chat(seq: 20)],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );

    await _open(tester, repo, _chat(seq: 20));

    expect(find.textContaining('رسالة 17'), findsNothing,
        reason: 'تحت cleared_seq المحفوظ — ممنوعة تظهر حتى من غير شبكة');
    expect(find.textContaining('رسالة 18'), findsOneWidget);
  });
}
