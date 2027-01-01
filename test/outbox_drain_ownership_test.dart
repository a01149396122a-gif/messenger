// تصريف طابور الإرسال ملك التطبيق، مش ملك شاشة المحادثة.
//
// كان المؤقّت اللي بيصرف الطابور جوه `_ChatScreenState` وبيتشال مع
// `dispose`: المستخدم يقفل الشات (أو يتنقّل) والرسايل المستنية تقف لحد ما
// يفتح شات تاني. الاختبارات دي بتثبت إن التصريف بيكمّل من غير أي شاشة،
// وإن العنصر اللي محدش بيحاول يبعته بيتعلن فاشل بدل ما يفضل «بتتبعت».
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/outbox_flusher.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// تخزين الطابور في الذاكرة — نفس الملف بيفضل موجود لو «التطبيق اتقفل».
class _MemoryStore implements OutboxStore {
  String? raw;
  @override
  Future<String?> read() async => raw;
  @override
  Future<void> write(String data) async => raw = data;
  @override
  Future<void> clear() async => raw = null;
  @override
  Future<void> quarantine() async => raw = null;
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

const AppUser _me = AppUser(
  id: 'u1',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

Future<void> _enqueue(List<String> ids, {String chatId = 'chat-1'}) async {
  for (final id in ids) {
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: id,
      chatId: chatId,
      text: 'رسالة $id',
      createdAt: DateTime.now(),
    ));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    OutboxFlusher.sweepInterval = const Duration(milliseconds: 100); // design-lint: ok
    await Outbox.instance.useUser('u1');
  });

  tearDown(() {
    OutboxFlusher.stopSweeper();
    OutboxFlusher.sweepInterval = const Duration(seconds: 10); // design-lint: ok
    OutboxFlusher.stalePendingAge = const Duration(seconds: 60); // design-lint: ok
  });

  testWidgets('قفل الشات في نص الدفعة: مفيش رسالة بتضيع والدفعة بتكمّل',
      (WidgetTester tester) async {
    Outbox.instance.useStoreForTest(_MemoryStore());
    await _enqueue(<String>['c1', 'c2', 'c3']);

    final FakeRepository repo = FakeRepository(
      me: _me,
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    // أول إرسال بيعلّق: الدفعة واقفة في نصها.
    repo.sendGate = Completer<void>();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(ChatScreen(
      repository: repo,
      me: repo.me,
      chat: directChat(),
    )));
    await _settle(tester);
    expect(
      repo.calls.where((String c) => c.startsWith('sendMessage:')),
      isNotEmpty,
      reason: 'الدفعة بدأت والشاشة مفتوحة',
    );

    // المستخدم قفل الشات في نص الدفعة.
    await tester.pumpWidget(_app(const SizedBox.shrink()));
    await _settle(tester);
    expect(
      (await Outbox.instance.forChat('chat-1')).length,
      3,
      reason: 'قفل الشاشة مش بيضيّع أي رسالة من الطابور',
    );

    // من غير أي شاشة محادثة في الشجرة، الدفعة بتكمّل.
    repo.sendGate!.complete();
    OutboxFlusher.startSweeper(repository: repo, uid: 'u1');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(await Outbox.instance.forChat('chat-1'), isEmpty,
        reason: 'الطابور اتصرف كله بعد ما الشات اتقفل');
    expect(
      repo.calls.where((String c) => c.startsWith('sendMessage:')).length,
      3,
      reason: 'التلات رسايل وصلت للسيرفر مرة واحدة كل واحدة',
    );
    // المؤقّت بيتقفل جوه الاختبار: الـtearDown بيتأخر عن فحص المؤقّتات.
    OutboxFlusher.stopSweeper();
  });

  test('الطابور بيتصرف من غير أي شاشة محادثة أصلًا', () async {
    final FakeRepository repo = FakeRepository(me: _me);
    Outbox.instance.useStoreForTest(_MemoryStore());
    await _enqueue(<String>['c1', 'c2']);
    // محاولة واحدة بتفشل (النت قطع)، والباقي بيكمّل بعد رجوعه.
    repo.sendError = const SocketException('offline');
    OutboxFlusher.startSweeper(repository: repo, uid: 'u1');
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final List<OutboxItem> afterFail = await Outbox.instance.forChat('chat-1');
    expect(afterFail, isNotEmpty, reason: 'اللي فشل بيفضل في الطابور');
    expect(afterFail.every((OutboxItem i) => i.attempts > 0), isTrue,
        reason: 'المحاولة اتسجلت، يعني التصريف شغال فعلًا');

    // النت رجع: التطبيق بيصفّر الباك أوف، والتصريف بيكمّل لوحده.
    await Outbox.instance.makeAllDue();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(await Outbox.instance.forChat('chat-1'), isEmpty,
        reason: 'مفيش شاشة مفتوحة، وبرضه الطابور اتصرف');
  });

  test('إعادة تشغيل التطبيق بتكمّل التصريف من الطابور المحفوظ', () async {
    final _MemoryStore store = _MemoryStore();
    Outbox.instance.useStoreForTest(store);
    await _enqueue(<String>['c1', 'c2']);

    // التطبيق اتقفل قبل ما حد يحاول يبعت: الذاكرة بتضيع، الملف بيفضل.
    OutboxFlusher.stopSweeper();
    Outbox.instance.useStoreForTest(store);
    expect((await Outbox.instance.all()).length, 2,
        reason: 'الطابور عاش على القرص بعد القفل');

    final FakeRepository repo = FakeRepository(me: _me);
    OutboxFlusher.startSweeper(repository: repo, uid: 'u1');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(await Outbox.instance.all(), isEmpty,
        reason: 'أول ما التطبيق يفتح، الطابور بيتصرف');
  });

  test('عنصر مستحق من غير ولا محاولة بيتعلن فاشل بدل «بتتبعت» للأبد',
      () async {
    Outbox.instance.useStoreForTest(_MemoryStore());
    OutboxFlusher.stalePendingAge = const Duration(milliseconds: 300); // design-lint: ok
    final FakeRepository repo = FakeRepository(me: _me);
    // أول رسالة بتعلّق (سوكت مفتوح): اللي وراها مش هياخد ولا محاولة.
    final Completer<void> gate = Completer<void>();
    repo.sendGate = gate;
    await _enqueue(<String>['c1', 'c2']);

    OutboxFlusher.startSweeper(repository: repo, uid: 'u1');
    await Future<void>.delayed(const Duration(milliseconds: 900));

    final List<OutboxItem> items = await Outbox.instance.forChat('chat-1');
    final List<OutboxItem> failed =
        items.where((OutboxItem i) => i.failed).toList();
    expect(failed.length, 1,
        reason: 'العنصر اللي محدش حاول يبعته بيتعلن فاشل بزر «حاول تاني»');
    expect(failed.single.attempts, 0,
        reason: 'الفشل هنا سببه إن محدش حاول، مش إن المحاولة رجعت بخطأ');
    expect(
      items.where((OutboxItem i) => !i.failed).length,
      1,
      reason: 'الرسالة اللي شغالة في المحاولة ما بتتعلنش فاشلة وهي بتحاول',
    );

    gate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
}
