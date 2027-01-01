import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/message_send_rejection.dart';
import 'package:messenger/data/outbox_flusher.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';

/// رفض السيرفر **الدائم** (42501/403: محظور، مش عضو، مش مسموح).
///
/// العيب اللي بيتغطى هنا: الشات كان بيعرض «السيرفر رفض رسالة» + «حاول
/// تاني»، والفقاعة بعلامة خطأ. إعادة المحاولة مستحيلة النجاح، فالمستخدم
/// بيدوس للأبد. المطلوب دلوقتي: سبب مفهوم، مفيش «حاول تاني»، والرسالة
/// نفسها تفضل ظاهرة (مش تتشال ومش تختفي).
Widget chatApp(FakeRepository repo) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    );

FakeRepository emptyRepo() => FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );

/// فريمات محدودة بدل pumpAndSettle: الفقاعة «بتتبعت» فيها سبينر شغّال
/// على طول، وpumpAndSettle بيستنى للأبد.
Future<void> pumpFrames(WidgetTester tester, [int frames = 30]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void resetOutbox() {
  Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_test'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    NetworkStatus.instance.debugSetOnline(true);
  });

  tearDown(() {
    NetworkStatus.instance.debugSetOnline(true);
    Outbox.instance.useStoreForTest(null);
  });

  testWidgets('رفض دائم (42501): مفيش «حاول تاني»، فيه السبب، والرسالة باقية',
      (tester) async {
    resetOutbox();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = emptyRepo();
    repo.sendError = const PostgrestException(
      message: 'new row violates row-level security policy for table "messages"',
      code: '42501',
    );

    await tester.pumpWidget(chatApp(repo));
    await pumpFrames(tester);

    await tester.enterText(find.byType(TextField).first, 'رسالة مرفوضة');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byIcon(Icons.send_rounded), warnIfMissed: false);
    await pumpFrames(tester);
    // الحفظ في الطابور بيكمّل بعد ما الشاشة تعلّم الفقاعة فاشلة.
    await tester.pump(const Duration(milliseconds: 300));

    // 1) السبب ظاهر في الشريط، ومفيش زرار إعادة محاولة خالص.
    expect(find.textContaining('مش هينفع تبعتها'), findsOneWidget,
        reason: 'الشريط لازم يقول «مش هينفع تبعتها» + السبب');
    expect(find.textContaining('مش مسموح'), findsWidgets,
        reason: 'السبب بلغة المستخدم لازم يبان');
    expect(find.text('حاول تاني'), findsNothing,
        reason: 'إعادة المحاولة مستحيلة النجاح — الزرار ممنوع');
    expect(find.text('جرّب تاني'), findsNothing,
        reason: 'ولا زرار «جرّب تاني» بتاع الطابور المستني');

    // 2) الرسالة نفسها لسه على الشاشة بعلامة خطأ (المستخدم لازم يعرف
    // إنها ما اتبعتتش، ومن غير ما يشوف السبب بدل كلامه).
    expect(find.text('رسالة مرفوضة'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline_rounded), findsWidgets);

    // 3) الطابور حافظها كرفض دائم بسبب مفهوم — مش «فاشلة بزر حاول تاني».
    final queued = await Outbox.instance.forChat('chat-1');
    expect(queued.length, 1);
    expect(queued.single.failed, isTrue);
    expect(queued.single.permanentError, isNotNull);
    expect(queued.single.text, 'رسالة مرفوضة');
  });

  testWidgets('الرفض الدائم بيفضل ظاهر بعد إعادة فتح المحادثة (بنصه)',
      (tester) async {
    resetOutbox();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = emptyRepo();
    repo.sendError = const PostgrestException(
      message: 'Forbidden',
      code: '403',
    );

    await tester.pumpWidget(chatApp(repo));
    await pumpFrames(tester);
    await tester.enterText(find.byType(TextField).first, 'هتترفض دائمًا');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byIcon(Icons.send_rounded), warnIfMissed: false);
    await pumpFrames(tester);
    await tester.pump(const Duration(milliseconds: 300));

    // "قفل وفتح": شاشة جديدة، نفس الطابور على الجهاز.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pumpWidget(chatApp(repo));
    await pumpFrames(tester, 40);

    // النص نفسه هو اللي بيفضل ظاهر — مش رسالة السبب بدل الكلام.
    expect(find.text('هتترفض دائمًا'), findsOneWidget,
        reason: 'نص المستخدم لازم يفضل محفوظ ومعروض بعد إعادة الفتح');
    expect(find.text(PermanentSendRejection.notAllowedText), findsNothing,
        reason: 'السبب ممنوع ياخد مكان نص الرسالة في الفقاعة');
    expect(find.textContaining('مش هينفع تبعتها'), findsOneWidget);
    expect(find.text('حاول تاني'), findsNothing);
  });

  testWidgets('خطأ 5xx مؤقت: «حاول تاني» لسه موجود', (tester) async {
    resetOutbox();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = emptyRepo();
    repo.sendError = const PostgrestException(
      message: 'internal server error',
      code: 'XX000',
    );

    await tester.pumpWidget(chatApp(repo));
    await pumpFrames(tester);
    await tester.enterText(find.byType(TextField).first, 'خطأ مؤقت');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byIcon(Icons.send_rounded), warnIfMissed: false);
    await pumpFrames(tester);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('السيرفر رفض'), findsWidgets);
    expect(find.text('حاول تاني'), findsOneWidget,
        reason: 'الفشل العابر لازم يفضل معاه إعادة محاولة');
    expect(find.textContaining('مش هينفع تبعتها'), findsNothing);

    final queued = await Outbox.instance.forChat('chat-1');
    expect(queued.single.permanentError, isNull);
  });

  testWidgets('الشبكة قطعت: «جرّب تاني» لسه موجود ومفيش رفض دائم',
      (tester) async {
    resetOutbox();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = emptyRepo();
    repo.sendError = const SocketException('no route to host');

    await tester.pumpWidget(chatApp(repo));
    await pumpFrames(tester);
    await tester.enterText(find.byType(TextField).first, 'مستنية النت');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byIcon(Icons.send_rounded), warnIfMissed: false);
    await pumpFrames(tester);

    expect(find.text('جرّب تاني'), findsOneWidget);
    expect(find.textContaining('مش هينفع تبعتها'), findsNothing);

    final queued = await Outbox.instance.forChat('chat-1');
    expect(queued.single.permanentError, isNull);
    expect(queued.single.failed, isFalse);
  });

  test('الطابور: رفض 42501 بيتعلّم دائم من أول مرة ومش بيتعاد', () async {
    resetOutbox();
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c-perm',
      chatId: 'chat-1',
      text: 'رسالة هتترفض',
      createdAt: DateTime.now(),
    ));
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    repo.sendError = const PostgrestException(
      message: 'new row violates row-level security policy',
      code: '42501',
    );

    await OutboxFlusher.flush(repository: repo, uid: 'me');

    var item = (await Outbox.instance.forChat('chat-1')).single;
    expect(item.failed, isTrue);
    expect(item.permanentError, PermanentSendRejection.notAllowedText);
    expect(item.text, 'رسالة هتترفض', reason: 'الرسالة نفسها ما تتشالش');
    expect(item.nextAttemptAt, isNull, reason: 'مفيش إعادة محاولة مجدولة');

    // تفريغ تاني: العنصر المرفوض دائمًا مش بيتبعت تاني.
    final before = repo.calls.where((c) => c.startsWith('sendMessage:')).length;
    await OutboxFlusher.flush(repository: repo, uid: 'me');
    expect(
      repo.calls.where((c) => c.startsWith('sendMessage:')).length,
      before,
      reason: 'الرفض الدائم مش بيتحاول تاني',
    );
    item = (await Outbox.instance.forChat('chat-1')).single;
    expect(item.permanentError, isNotNull);
  });
}
