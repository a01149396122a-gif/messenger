import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_custom_lists.dart';
import 'package:messenger/data/quick_replies.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// القوائم المخصصة (ك-٢): شريحة السهم بتفتح «قوائم إضافية»، «قائمة جديدة»
/// بتعمل قايمة فعلية بتظهر كشريحة وبتفلتر، والإدارة مسار ظاهر.
const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _direct({
  required String id,
  required String uid,
  required String name,
  required String preview,
}) =>
    ChatSummary(
      id: id,
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: uid,
          role: ChatRole.member,
          username: name,
          displayName: name,
        ),
      ],
      lastMessageText: preview,
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: uid,
    );

Future<FakeRepository> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  await ChatCustomListsStore.instance.resetForTest();
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final FakeRepository repo = FakeRepository(
    me: _me,
    chats: <ChatSummary>[
      _direct(id: 'c1', uid: 'sara', name: 'سارة', preview: 'تمام'),
      _direct(id: 'c2', uid: 'mona', name: 'منى', preview: 'ابعتلي الملف'),
    ],
  );
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Cairo'),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
  return repo;
}

Finder _menuRow(String label) =>
    find.widgetWithText(PopupMenuItem<String>, label);

/// بتفتح شريحة السهم جنب شرائح الفلتر.
Future<void> _openChipMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('chat_lists_add_chip')));
  await tester.pumpAndSettle();
}

/// بتعمل قايمة جديدة اسمها [name] وفيها محادثة [chatTitle].
Future<void> _createList(
  WidgetTester tester, {
  required String name,
  required String chatTitle,
}) async {
  await _openChipMenu(tester);
  await tester.tap(_menuRow('قائمة جديدة'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    ),
    name,
  );
  await tester.tap(find.text('التالي'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(CheckboxListTile, chatTitle));
  await tester.pumpAndSettle();
  // زرار «تم (١)» — العدد بيتغيّر مع الاختيار، فبنستهدف النص بالظبط.
  await tester.tap(find.text('تم (١)'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('شريحة السهم بتفتح «قوائم إضافية»: المجموعات + قائمة جديدة + '
      'إدارة القوائم', (WidgetTester t) async {
    await _pump(t);
    await _openChipMenu(t);
    expect(_menuRow('المجموعات'), findsOneWidget);
    expect(_menuRow('قائمة جديدة'), findsOneWidget);
    // الإدارة مسار ظاهر مش ضغطة مطولة مخفية.
    expect(_menuRow('إدارة القوائم'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('«قائمة جديدة» بتعمل شريحة وبتفلتر القايمة', (WidgetTester t) async {
    await _pump(t);
    await _createList(t, name: 'العيلة', chatTitle: 'سارة');
    // الشريحة ظهرت باسم القايمة.
    expect(find.text('العيلة'), findsOneWidget);
    // والفلتر شغال: منى مش في القايمة.
    expect(find.text('منى'), findsNothing);
    expect(find.text('سارة'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('«إدارة القوائم» بتفتح شاشة القوائم', (WidgetTester t) async {
    await _pump(t);
    await _openChipMenu(t);
    await t.tap(_menuRow('إدارة القوائم'));
    await t.pumpAndSettle();
    expect(find.text('قوائم مخصصة'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('المخزن: إنشاء، عضوية، إعادة تسمية، حذف', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final ChatCustomListsStore store = ChatCustomListsStore.instance;
    await store.resetForTest();

    // اسم فاضي = مفيش قايمة.
    expect(await store.create('   '), isNull);

    final ChatCustomList? created =
        await store.create('العيلة', chatIds: <String>['c1']);
    expect(created, isNotNull);
    expect(store.byId(created!.id)?.contains('c1'), isTrue);

    await store.setMember(created.id, 'c2', true);
    expect(store.byId(created.id)?.chatIds, <String>['c1', 'c2']);

    await store.setMember(created.id, 'c1', false);
    expect(store.byId(created.id)?.chatIds, <String>['c2']);

    await store.rename(created.id, 'الأصحاب');
    expect(store.byId(created.id)?.name, 'الأصحاب');

    // الحفظ: المفتاح اتكتب في التخزين فعلًا.
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(ChatCustomListsStore.storageKey),
      contains('الأصحاب'),
    );

    await store.remove(created.id);
    expect(store.byId(created.id), isNull);
  });

  test('الردود السريعة: إضافة، منع التكرار، ترتيب، حذف', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final QuickRepliesStore store = QuickRepliesStore.instance;
    await store.resetForTest();

    await store.add('  تمام  ');
    expect(store.replies.value, <String>['تمام']);

    await store.add('تمام');
    expect(store.replies.value.length, 1);

    await store.add('هوصل بعد شوية');
    expect(store.replies.value.first, 'هوصل بعد شوية');

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(QuickRepliesStore.storageKey)?.length, 2);

    await store.remove('تمام');
    expect(store.replies.value, <String>['هوصل بعد شوية']);
  });
}
