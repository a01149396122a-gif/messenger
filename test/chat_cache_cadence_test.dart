import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// إيقاع الحفظ: إمتى الرسايل بتوصل القرص فعلًا.
///
/// الشاشة بتحفظ بعد ثانيتين من آخر تغيير (`_cacheSaveDebounce`)، وفورًا في
/// تلات حالات بس: قفل الشات (`dispose`)، التطبيق بيروح للخلفية (`paused`)،
/// أو `detached`. الاختبارات دي بتثبت الإيقاع ده — وبتثبت إن أي رسالة
/// بتوصل قبل المؤقت بشوية مش على القرص لحد ما حاجة من التلاتة تحصل.
ChatMessage _message(int seq) => ChatMessage(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      senderId: seq.isEven ? 'friend' : 'me',
      content: 'رسالة $seq',
      createdAt: DateTime(2026, 12, 20, 10, 0).add(Duration(minutes: seq)),
      revision: 100 + seq,
    );

Widget _app(FakeRepository repo) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    );

/// بيسيب الـasync الحقيقي (الـisolate بتاع الترميز والكتابة) يخلص.
Future<void> _settleRealAsync(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump();
  }
}

Future<List<int>> _onDisk() async =>
    (await LocalMessageStore().load('chat-1')).map((m) => m.seq).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StreamController<List<ChatMessage>> live;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'u1';
    LocalMessageStore.debugPrefs = SharedPreferences.getInstance;
    LocalMessageStore.debugResetWrites();
    live = StreamController<List<ChatMessage>>.broadcast();
  });

  tearDown(() async {
    await live.close();
    LocalMessageStore.currentUser = null;
    LocalMessageStore.debugPrefs = SharedPreferences.getInstance;
    LocalMessageStore.debugResetWrites();
  });

  Future<FakeRepository> openChat(WidgetTester tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[_message(1)],
      },
    );
    repo.watchController = live;
    await tester.pumpWidget(_app(repo));
    live.add(<ChatMessage>[_message(1)]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return repo;
  }

  testWidgets('قتل التطبيق جوه الـ٢ ثانية: الرسالة الجديدة مش على القرص',
      (tester) async {
    await openChat(tester);
    // أول صفحة وصلت → الحفظ اتجدول، بس لسه ما نَفَّذش.
    live.add(<ChatMessage>[_message(1), _message(2)]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await _settleRealAsync(tester);

    final disk = await _onDisk();
    // ignore: avoid_print
    print('CADENCE killAt300ms onDisk=$disk');
    expect(disk, isNot(contains(2)),
        reason: 'آخر ٢ ثانية من التغييرات لسه في الذاكرة بس');
  });

  testWidgets('بعد الـ٢ ثانية: الرسالة الجديدة بتوصل القرص', (tester) async {
    await openChat(tester);
    live.add(<ChatMessage>[_message(1), _message(2)]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2100));
    await _settleRealAsync(tester);

    final disk = await _onDisk();
    // ignore: avoid_print
    print('CADENCE afterDebounce onDisk=$disk');
    expect(disk, contains(2));
  });

  testWidgets('التطبيق راح للخلفية: الحفظ بيتنفّذ فورًا', (tester) async {
    await openChat(tester);
    live.add(<ChatMessage>[_message(1), _message(2)]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    await _settleRealAsync(tester);

    final disk = await _onDisk();
    // ignore: avoid_print
    print('CADENCE paused onDisk=$disk');
    expect(disk, contains(2));
  });

  testWidgets('قفل الشات (dispose): الحفظ بيتنفّذ فورًا', (tester) async {
    await openChat(tester);
    live.add(<ChatMessage>[_message(1), _message(2)]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // المستخدم رجع للقايمة: الشات بيتقفل.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await _settleRealAsync(tester);

    final disk = await _onDisk();
    // ignore: avoid_print
    print('CADENCE disposed onDisk=$disk');
    expect(disk, contains(2));
  });
}
