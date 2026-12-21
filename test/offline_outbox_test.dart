import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/data/offline_error.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/outbox_flusher.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// اختبارات طابور الإرسال وقت انقطاع النت.
///
/// كل اللي هنا بيشتغل على الشاشة الحقيقية (ChatScreen) مع ريبو في الذاكرة،
/// وطابور حقيقي على تخزين SharedPreferences المزيّف — يعني بنختبر نفس
/// المسار اللي بيشتغل في المتصفح (localStorage) مش نسخة منه.
Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

/// بنقدّم الإطارات بعدد محدود بدل pumpAndSettle: فقاعة "بتتبعت" فيها
/// سبينر شغال على طول، فـpumpAndSettle بيستنى للأبد (وكان بيخلي المؤقت
/// الدوري يشتغل ويبعت الرسالة في نص الاختبار).
Future<void> pumpFrames(WidgetTester tester, [int frames = 8]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // كل اختبار يبدأ بطابور فاضي وتخزين مزيّف جديد.
    Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_test'));
    NetworkStatus.instance.debugSetOnline(true);
  });

  tearDown(() {
    NetworkStatus.instance.debugSetOnline(true);
    Outbox.instance.useStoreForTest(null);
  });

  test('الطابور بيعيش بعد إعادة التحميل (نفس المسار اللي على الويب)', () async {
    final item = OutboxItem(
      clientMsgId: 'c-reload',
      chatId: 'chat-1',
      text: 'رسالة قبل الريلود',
      createdAt: DateTime.parse('2026-12-21T00:00:00Z'),
    );
    expect(await Outbox.instance.enqueue(item), isTrue);

    // "إعادة تحميل": الذاكرة بتتصفّر والقرص/الـprefs بيفضل.
    Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_test'));
    final restored = await Outbox.instance.all();

    expect(restored.length, 1);
    expect(restored.first.clientMsgId, 'c-reload');
    expect(restored.first.text, 'رسالة قبل الريلود');
  });

  test('الترتيب محفوظ والتكرار بنفس الـ id مش بيتضاف مرتين', () async {
    final now = DateTime.parse('2026-12-21T00:00:00Z');
    for (var i = 0; i < 3; i++) {
      await Outbox.instance.enqueue(OutboxItem(
        clientMsgId: 'c$i',
        chatId: 'chat-1',
        text: 'رسالة $i',
        createdAt: now.add(Duration(seconds: i)),
      ));
    }
    // نفس الرسالة تاني (ضغطة مكررة): مش بتتضاف.
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c1',
      chatId: 'chat-1',
      text: 'رسالة 1',
      createdAt: now,
    ));

    final all = await Outbox.instance.all();
    expect(all.map((e) => e.clientMsgId).toList(), <String>['c0', 'c1', 'c2']);
  });

  test('makeDue بتصفّر الباك أوف عشان "جرّب تاني" تحاول فعلًا', () async {
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c-backoff',
      chatId: 'chat-1',
      text: 'مستنية',
      createdAt: DateTime.now(),
    ));
    await Outbox.instance.postpone(
      'c-backoff',
      attempts: 3,
      nextAttemptAt: DateTime.now().add(const Duration(minutes: 10)),
    );
    expect((await Outbox.instance.all()).first.nextAttemptAt!.isAfter(DateTime.now()), isTrue);

    final changed = await Outbox.instance.makeDue('chat-1');
    expect(changed, 1);
    expect((await Outbox.instance.all()).first.nextAttemptAt!.isAfter(DateTime.now()), isFalse);
  });

  testWidgets('إرسال والنت مقطوع: فقاعة + بانر بعدد الطابور + الطابور محفوظ',
      (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await pumpFrames(tester);

    // المتصفح بيقول مفيش نت.
    NetworkStatus.instance.debugSetOnline(false);
    await tester.pump();

    await tester.enterText(find.byType(TextField).first, 'رسالة والنت مقطوع');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await pumpFrames(tester);

    // 1) الرسالة ظاهرة على الشاشة (مش ضاعت).
    expect(find.text('رسالة والنت مقطوع'), findsOneWidget);
    // 2) بانر ثابت بيقول مفيش نت وعدد الرسايل.
    expect(find.text('مفيش نت — رسالة مستنية'), findsOneWidget);
    expect(find.text('جرّب تاني'), findsOneWidget);
    // 3) الشبكة ما اتحاولتش أصلًا، والرسالة في الطابور المحفوظ.
    expect(repo.calls.where((c) => c.startsWith('sendMessage:')), isEmpty);
    final queued = await Outbox.instance.forChat('chat-1');
    expect(queued.length, 1);
    expect(queued.first.text, 'رسالة والنت مقطوع');
  });

  testWidgets('أول ما النت يرجع: بتتبعت لوحدها والبانر بيختفي', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await pumpFrames(tester);

    NetworkStatus.instance.debugSetOnline(false);
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'هتتبعت لوحدها');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await pumpFrames(tester);
    expect(await Outbox.instance.count, 1);

    // النت رجع.
    NetworkStatus.instance.debugSetOnline(true);
    await pumpFrames(tester);

    expect(repo.calls.any((c) => c == 'sendMessage:هتتبعت لوحدها'), isTrue);
    expect(await Outbox.instance.count, 0);
    expect(find.textContaining('مستنية'), findsNothing);
  });

  testWidgets('رسالة معلّقة في الطابور بتظهر تاني بعد فتح الشات (مش بتختفي)',
      (tester) async {
    // طابور فيه رسالة من "جلسة سابقة".
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c-prev',
      chatId: 'chat-1',
      text: 'رسالة من قبل الريلود',
      createdAt: DateTime.now(),
    ));
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    // السيرفر مش رادّ: بتفضل مستنية.
    repo.sendGate = Completer<void>();

    await tester.pumpWidget(chatApp(repo, directChat()));
    await pumpFrames(tester);

    expect(find.text('رسالة من قبل الريلود'), findsOneWidget);
    expect(find.textContaining('مستنية'), findsWidgets);
  });

  testWidgets('إرسال معلّق مابيقفلش الزرار: الرسالة الجديدة بتروح مش بتختفي',
      (tester) async {
    final gate = Completer<void>();
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    repo.sendGate = gate;
    await tester.pumpWidget(chatApp(repo, directChat()));
    await pumpFrames(tester);

    // أول رسالة: السيرفر مش بيرد (الطلب معلّق).
    await tester.enterText(find.byType(TextField).first, 'الأولى');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();

    // تانية قبل ما الأولى ترجع.
    await tester.enterText(find.byType(TextField).first, 'التانية');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();

    expect(repo.calls.where((c) => c.startsWith('sendMessage:')).toList(),
        containsAll(<String>['sendMessage:الأولى', 'sendMessage:التانية']));

    gate.complete();
    await pumpFrames(tester);
  });

  test('فشل الشبكة في المتصفح بيتعرف كـ offline', () async {
    // الأخطاء اللي بترميها المتصفحات لما النت يقطع.
    final errors = <Object>[
      SocketException('no route to host'),
      TimeoutException('slow'),
      Exception('ClientException: Failed to fetch'),
      Exception('XMLHttpRequest error.'),
      Exception('TypeError: Failed to fetch'),
    ];
    for (final e in errors) {
      expect(isOfflineError(e), isTrue, reason: '$e');
    }
  });

  test('التراجع الأسي محفوظ بعد إعادة التحميل', () async {
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c-b',
      chatId: 'chat-1',
      text: 'x',
      createdAt: DateTime.now(),
    ));
    final next = DateTime.now().add(const Duration(minutes: 5));
    await Outbox.instance.postpone('c-b', attempts: 2, nextAttemptAt: next);
    Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_test'));
    final restored = await Outbox.instance.forChat('chat-1');
    expect(restored.single.attempts, 2);
    expect(restored.single.nextAttemptAt!.isAfter(DateTime.now()), isTrue);
  });

  test('OutboxFlusher.flush بيحاول بس اللي وقته جاي', () async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c-future',
      chatId: 'chat-1',
      text: 'مش وقته',
      createdAt: DateTime.now(),
    ));
    await Outbox.instance.postpone(
      'c-future',
      attempts: 1,
      nextAttemptAt: DateTime.now().add(const Duration(minutes: 10)),
    );

    await OutboxFlusher.flush(repository: repo, uid: 'me');
    expect(repo.calls.where((c) => c.startsWith('sendMessage:')), isEmpty);
    expect(await Outbox.instance.count, 1);
  });
}
