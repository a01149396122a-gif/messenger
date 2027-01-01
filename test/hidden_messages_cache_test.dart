import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// «حذف عندي» بيخفي الرسالة عند السيرفر بس (صف في `message_hides`)،
/// والكاش المحلي كان لسه بيرجّعها عند الفتح — فالرسالة تختفي وتفضل مخفية
/// على السيرفر، وبعد الخروج والدخول ترجع من الكاش. الحل الوحيد كان مسح
/// كاش الشات، وده اللي الاختبارات دي بتحرسه.
///
/// الشكل اللي بيشتغل: معرّفات المخفي بتتحفظ محليًا، وبتتفلتر وقت التحميل،
/// وبتتسجل **بعد** ما السيرفر يقبل بس.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'u1';
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
  });

  List<ChatMessage> two() => <ChatMessage>[
        message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'واحد'),
        message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'اتنين'),
      ];

  test('المخفي بيتشال من الكاش وقت التحميل، والتاني بيفضل', () async {
    final store = LocalMessageStore();
    await store.save('chat-1', two());
    await store.addHidden('chat-1', <String>['m1']);

    final loaded = await store.load('chat-1');
    expect(loaded.map((m) => m.id), <String>['m2']);
  });

  test('الطقم بيفضل بعد إعادة الفتح (مخزن جديد على نفس التخزين)', () async {
    await LocalMessageStore().save('chat-1', two());
    await LocalMessageStore().addHidden('chat-1', <String>['m1']);

    // «إعادة تشغيل»: مخزن جديد، نفس SharedPreferences.
    final reopened = LocalMessageStore();
    expect(await reopened.loadHidden('chat-1'), <String>{'m1'});
    expect(
      (await reopened.load('chat-1')).map((m) => m.id),
      <String>['m2'],
    );
  });

  test('الطقم مش بيتسرّب لحساب تاني على نفس الجهاز', () async {
    await LocalMessageStore().save('chat-1', two());
    await LocalMessageStore().addHidden('chat-1', <String>['m1']);

    LocalMessageStore.currentUser = 'u2';
    await LocalMessageStore().save('chat-1', two());
    expect((await LocalMessageStore().load('chat-1')).length, 2);
  });

  test('مسح المحادثة بيمسح الطقم معاها', () async {
    final store = LocalMessageStore();
    await store.save('chat-1', two());
    await store.addHidden('chat-1', <String>['m1']);
    await store.clear('chat-1');

    expect(await store.loadHidden('chat-1'), isEmpty);
    // رسالة جديدة بنفس المعرّف (نفس المحادثة بعد المسح) مش بتتشال بالغلط.
    await store.save('chat-1', two());
    expect((await store.load('chat-1')).length, 2);
  });

  test('السقف: أقدم المعرّفات بتتشال قبل الأحدث', () async {
    final store = LocalMessageStore();
    final ids = <String>[
      for (int i = 0; i < LocalMessageStore.maxHiddenPerChat + 5; i++) 'id-$i',
    ];
    await store.addHidden('chat-1', ids);
    final hidden = await store.loadHidden('chat-1');
    expect(hidden.length, LocalMessageStore.maxHiddenPerChat);
    expect(hidden.contains('id-0'), isFalse, reason: 'الأقدم اتشال');
    expect(hidden.contains('id-${ids.length - 1}'), isTrue);
  });

  testWidgets('فتح المحادثة: الرسالة المخفية مش بترجع من الكاش',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 800);
    addTearDown(tester.view.reset);

    final store = LocalMessageStore();
    await store.save('chat-1', two());
    await store.addHidden('chat-1', <String>['m1']);

    // السيرفر مش بيرجّع المخفية (سياسة القراءة بتستثنيها)، والكاش فيه
    // الاتنين. اللي بيظهر لازم يكون m2 بس.
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('اتنين'), findsOneWidget);
    expect(find.text('واحد'), findsNothing);
  });
}
