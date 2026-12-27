// «حذف عندي» لازم يفضل محذوف بعد reload.
//
// العيب اللي كان: الطلب بيوصل السيرفر بعد مهلة التراجع (٦ ثواني) والمؤقت
// في الذاكرة بس. لو التطبيق اتقفل أو اتعمله reload في المهلة، الطلب ما
// اتبعتش والرسالة ترجع تاني كأن المستخدم ما داسش. الحل: المعرّف بيتسجل
// على القرص لحظة الضغط، والفتحة الجاية بتكمّل النداء.
//
// بيتشغل بـ: flutter test test/delete_for_me_persist_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

class _OfflineDeleteRepository extends FakeRepository {
  _OfflineDeleteRepository({super.chats, super.messages});

  @override
  Future<int> deleteMyMessages(List<String> messageIds) async {
    calls.add('deleteMyMessages:offline');
    throw const SocketException('no network');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'u1';
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
  });

  Future<void> openChat(WidgetTester tester, FakeRepository repo) async {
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
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('الضغط على «حذف عندي» بيسجّل المعرّف قبل المهلة، وبعدها بيتنفذ',
      (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(
            id: 'm2',
            chatId: 'chat-1',
            seq: 2,
            senderId: 'me',
            content: 'ردي أنا',
            createdAt: DateTime.now(),
          ),
        ],
      },
    );
    await openChat(tester, repo);

    await tester.longPress(find.text('ردي أنا').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_for_me')));
    await tester.pumpAndSettle();

    // لسه في مهلة التراجع: السيرفر ما اتنداش، بس المعرّف على القرص —
    // ده اللي بيخلي reload في النص ما يضيّعش الطلب.
    expect(
      repo.calls.where((String c) => c.startsWith('deleteMyMessages')),
      isEmpty,
      reason: 'المهلة لسه شغالة، والنداء بعدها',
    );
    expect(
      await LocalMessageStore().loadPendingHides('chat-1'),
      <String>{'m2'},
      reason: 'المعرّف لازم يتكتب لحظة الضغط مش بعد الست ثواني',
    );

    // المهلة خلصت: النداء اتبعت، والرسالة اتسجلت مخفية والمستني اتفضّى.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(
      repo.calls.where((String c) => c.startsWith('deleteMyMessages')),
      hasLength(1),
    );
    final store = LocalMessageStore();
    expect(await store.loadPendingHides('chat-1'), isEmpty);
    expect(await store.loadHidden('chat-1'), <String>{'m2'});
  });

  testWidgets('reload في المهلة: الرسالة ما ترجعش، والنداء بيتكمّل في الفتحة',
      (tester) async {
    // حالة ما قبل الـreload: الرسالة في الكاش، والطلب مسجّل ومستني.
    final store = LocalMessageStore();
    await store.save('chat-1', <ChatMessage>[
      message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'واحد'),
      message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'اتنين'),
    ]);
    await store.addPendingHide('chat-1', <String>['m2']);

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'واحد'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'اتنين'),
        ],
      },
    );
    await openChat(tester, repo);

    expect(find.text('اتنين'), findsNothing,
        reason: 'المستني بيتحسب مخفي من أول فريم، مش يلمع ويختفي');
    expect(find.text('واحد'), findsOneWidget);
    expect(
      repo.calls.where((String c) => c.startsWith('deleteMyMessages')),
      hasLength(1),
      reason: 'الفتحة بتكمّل النداء اللي التطبيق اتقفل قبله',
    );
    expect(await store.loadPendingHides('chat-1'), isEmpty);
    expect(await store.loadHidden('chat-1'), <String>{'m2'});
  });

  testWidgets('reload والنت مقطوع: تفضل مخفية ومستنية للفتحة اللي بعدها',
      (tester) async {
    final store = LocalMessageStore();
    await store.save('chat-1', <ChatMessage>[
      message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'اتنين'),
    ]);
    await store.addPendingHide('chat-1', <String>['m2']);

    final repo = _OfflineDeleteRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'اتنين'),
        ],
      },
    );
    await openChat(tester, repo);

    expect(find.text('اتنين'), findsNothing,
        reason: 'فشل الشبكة مش سبب ترجّع الرسالة اللي المستخدم أخفاها');
    expect(await store.loadPendingHides('chat-1'), <String>{'m2'},
        reason: 'المحاولة الجاية في الفتحة اللي بعدها');
  });
}
