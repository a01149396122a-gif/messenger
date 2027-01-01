// فحص مفكك لقايمة المحادثات والبحث — كل بند probe معزول.
//
// الغرض: تأكيد أو نفي عيب على السلوك الفعلي (مش قراءة كود)، وتسجيل اللي
// شغال صح كمان.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _chat({
  required String id,
  required String name,
  String? preview,
  int minutesAgo = 10,
  int unread = 0,
  ChatType type = ChatType.direct,
}) =>
    ChatSummary(
      id: id,
      type: type,
      title: type == ChatType.group ? name : '',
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
          userId: 'u-$id',
          role: ChatRole.member,
          username: name,
          displayName: name,
        ),
      ],
      lastMessageText: preview ?? 'آخر رسالة في $name',
      lastMessageAt: DateTime(2026, 12, 31, 12, 0)
          .subtract(Duration(minutes: minutesAgo)),
      lastSenderId: 'u-$id',
      unreadCount: unread,
    );

ChatFlags _flag({bool pinned = false, bool archived = false, bool muted = false}) =>
    ChatFlags(
      pinnedAt: pinned ? DateTime(2026, 12, 30) : null,
      archivedAt: archived ? DateTime(2026, 12, 30) : null,
      mutedUntil: muted ? DateTime.now().add(const Duration(days: 3)) : null,
    );

/// ريبو بيسجّل المحادثة اللي اتعلمت مقروءة (الفيك بيسجّل seq بس).
class _ReadRepo extends FakeRepository {
  _ReadRepo({super.chats});

  final List<String> readChats = <String>[];

  @override
  Future<int> markRead({required String chatId, required int seq}) async {
    readChats.add(chatId);
    return super.markRead(chatId: chatId, seq: seq);
  }
}

/// ريبو بيسجّل نوع الفلتر اللي الواجهة بعتته.
class _TypedRepo extends FakeRepository {
  _TypedRepo({super.chats});
  final List<String> types = <String>[];

  @override
  Future<List<MessageSearchHit>> searchAllMessages(
    String query, {
    int limit = 30,
    String? type,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async {
    types.add('${type ?? 'all'}|${from == null ? 'any' : 'window'}');
    return super.searchAllMessages(query,
        limit: limit, type: type, senderId: senderId, from: from, to: to);
  }
}

Future<FakeRepository> _pump(
  WidgetTester tester, {
  required List<ChatSummary> chats,
  Map<String, ChatFlags> flags = const <String, ChatFlags>{},
  Size size = const Size(360, 780),
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(me: _me, chats: chats);
  repo.chatFlags.addAll(flags);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatListScreen(repository: repo, auth: AuthService(), me: _me),
  ));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _drain(WidgetTester tester) =>
    tester.pump(const Duration(minutes: 2));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ─────────────── القايمة الفاضية ───────────────
  testWidgets('فاضية: الحالة الفاضية + الزر العائم بيفتح شيت محادثة جديدة',
      (WidgetTester tester) async {
    await _pump(tester, chats: <ChatSummary>[]);
    expect(find.text('مفيش محادثات لسه'), findsOneWidget);
    expect(find.byKey(const Key('new_chat_fab')), findsOneWidget);
    await tester.tap(find.byKey(const Key('new_chat_fab')));
    await tester.pumpAndSettle();
    expect(find.text('محادثة جديدة'), findsWidgets);
    expect(tester.takeException(), isNull);
    await _drain(tester);
  });

  // ─────────────── المؤرشف ───────────────
  testWidgets('المؤرشف: المحادثة المؤرشفة مش في القايمة الرئيسية',
      (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'سارة'),
        _chat(id: 'c2', name: 'منى'),
      ],
      flags: <String, ChatFlags>{'c2': _flag(archived: true)},
    );
    expect(find.text('سارة'), findsOneWidget);
    expect(find.text('منى'), findsNothing, reason: 'المؤرشفة متخفية');
    expect(find.byTooltip('المؤرشفة'), findsOneWidget);
    await _drain(tester);
  });

  testWidgets('المؤرشف: شاشة الأرشيف بتعرضها والسحب لليمين بيرجّعها',
      (WidgetTester tester) async {
    final FakeRepository repo = await _pump(
      tester,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'سارة'),
        _chat(id: 'c2', name: 'منى'),
      ],
      flags: <String, ChatFlags>{'c2': _flag(archived: true)},
    );
    await tester.tap(find.byTooltip('المؤرشفة'));
    await tester.pumpAndSettle();
    expect(find.text('منى'), findsOneWidget);
    expect(find.text('سارة'), findsNothing);

    await tester.drag(find.text('منى'), const Offset(320, 0));
    await tester.pumpAndSettle();
    expect(
      repo.calls.where((String c) => c.startsWith('setChatArchived:c2')),
      isNotEmpty,
      reason: 'السحب في الأرشيف بيرجّع المحادثة للقايمة',
    );
    expect(tester.takeException(), isNull);
    await _drain(tester);
  });

  // ─────────────── المكتوم ───────────────
  testWidgets('المكتوم: بيظهر بأيقونة كتم ويفضل في القايمة والشارة بتعد',
      (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[_chat(id: 'c1', name: 'سارة', unread: 12)],
      flags: <String, ChatFlags>{'c1': _flag(muted: true)},
    );
    expect(find.byKey(const Key('chat-muted-c1')), findsOneWidget);
    expect(find.text('سارة'), findsOneWidget, reason: 'المكتوم مش بيتخفي');
    expect(find.text('١٢'), findsOneWidget, reason: 'الشارة لسه بتعد');
    await _drain(tester);
  });

  testWidgets('المكتوم: السحب لليسار بيكتم ٨ ساعات', (WidgetTester tester) async {
    final FakeRepository repo = await _pump(
      tester,
      chats: <ChatSummary>[_chat(id: 'c1', name: 'سارة')],
    );
    expect(find.byKey(const Key('chat-muted-c1')), findsNothing);
    await tester.drag(find.text('سارة'), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-muted-c1')), findsOneWidget,
        reason: 'السحب لليسار بيكتم');
    expect(tester.takeException(), isNull);
    await _drain(tester);
  });

  // ─────────────── الترتيب والمثبت ───────────────
  testWidgets('الترتيب: الأحدث فوق', (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'قديمة', minutesAgo: 300),
        _chat(id: 'c2', name: 'جديدة', minutesAgo: 2),
      ],
    );
    final double yNew = tester.getTopLeft(find.text('جديدة')).dy;
    final double yOld = tester.getTopLeft(find.text('قديمة')).dy;
    expect(yNew, lessThan(yOld), reason: 'الأحدث فوق');
    await _drain(tester);
  });

  testWidgets('المثبت: المثبتة فوق حتى لو أقدم', (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'قديمة', minutesAgo: 300),
        _chat(id: 'c2', name: 'جديدة', minutesAgo: 2),
      ],
      flags: <String, ChatFlags>{'c1': _flag(pinned: true)},
    );
    expect(find.byKey(const Key('chat-pin-c1')), findsOneWidget);
    final double yPinned = tester.getTopLeft(find.text('قديمة')).dy;
    final double yNew = tester.getTopLeft(find.text('جديدة')).dy;
    expect(yPinned, lessThan(yNew), reason: 'المثبتة فوق');
    await _drain(tester);
  });

  // ─────────────── غير المقروء ───────────────
  testWidgets('غير المقروء: شريحة «غير المقروءة» بتخفي المقروء',
      (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'مقروءة'),
        _chat(id: 'c2', name: 'مش مقروءة', unread: 3),
      ],
    );
    expect(find.text('مقروءة'), findsOneWidget);
    final Finder chip = find.textContaining('غير مقروءة');
    if (chip.evaluate().isEmpty) {
      fail('شريحة «غير مقروءة» مش موجودة في القايمة');
    }
    await tester.tap(chip.first);
    await tester.pumpAndSettle();
    expect(find.text('مش مقروءة'), findsOneWidget);
    expect(find.text('مقروءة'), findsNothing);
    await _drain(tester);
  });

  // ─────────────── السحب والحذف ───────────────
  testWidgets('السحب لليمين بيأرشف', (WidgetTester tester) async {
    final FakeRepository repo = await _pump(
      tester,
      chats: <ChatSummary>[_chat(id: 'c1', name: 'سارة')],
    );
    await tester.drag(find.text('سارة'), const Offset(320, 0));
    await tester.pumpAndSettle();
    expect(
      repo.calls.where((String c) => c == 'setChatArchived:c1:true'),
      isNotEmpty,
      reason: 'السحب لليمين = أرشفة',
    );
    expect(tester.takeException(), isNull);
    await _drain(tester);
  });

  testWidgets('الحذف: ضغطة مطولة ← حذف ← تأكيد ← المحادثة بتتشال',
      (WidgetTester tester) async {
    final FakeRepository repo = await _pump(
      tester,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'سارة'),
        _chat(id: 'c2', name: 'منى'),
      ],
    );
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('حذف'));
    await tester.pumpAndSettle();
    expect(find.text('تمسح المحادثة؟'), findsOneWidget);
    await tester.tap(find.text('امسح'));
    await tester.pumpAndSettle();
    expect(
      repo.calls.where((String c) => c.startsWith('clearChat:c1')),
      isNotEmpty,
      reason: 'الحذف بينادي clearChat',
    );
    expect(tester.takeException(), isNull);
    await _drain(tester);
  });

  // ─────────────── البحث العام ───────────────
  testWidgets('البحث: الأقسام التلاتة بتظهر مع بعض',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(
      me: _me,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'سارة'),
        _chat(id: 'g1', name: 'شلة القهوة', type: ChatType.group),
      ],
      messages: <String, List<ChatMessage>>{
        'c1': <ChatMessage>[
          ChatMessage(
            id: 'm1',
            chatId: 'c1',
            senderId: 'u-c1',
            content: 'قهوة بكرة الصبح',
            seq: 1,
            createdAt: DateTime(2026, 12, 31, 9, 0),
          ),
        ],
      },
    );
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: _me),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('chat_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'قهوة');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('المجموعات المشتركة'), findsOneWidget);
    expect(find.textContaining('رسايل فيها'), findsOneWidget);
    expect(find.textContaining('قهوة بكرة الصبح', findRichText: true), findsWidgets,
        reason: 'نتيجة الرسالة نفسها ظاهرة، مش بس القسم');
    await _drain(tester);
  });

  testWidgets('البحث: فلتر النوع بيتبعت للريبو', (WidgetTester tester) async {
    final _TypedRepo repo = _TypedRepo(chats: <ChatSummary>[_chat(id: 'c1', name: 'سارة')]);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: _me),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'سارة');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    final int before = repo.types.length;
    await tester.tap(find.text('صور'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    expect(repo.types.length, greaterThan(before),
        reason: 'تغيير الفلتر لازم يعيد البحث');
    expect(repo.types.last, startsWith('image'),
        reason: 'فلتر «صور» لازم يوصل للسيرفر بنوع image');
    await _drain(tester);
  });

  testWidgets('القفز للرسالة: نتيجة رسالة بتفتح المحادثة على الرسالة',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(
      me: _me,
      chats: <ChatSummary>[_chat(id: 'c1', name: 'سارة')],
      messages: <String, List<ChatMessage>>{
        'c1': <ChatMessage>[
          for (var i = 1; i <= 5; i++)
            ChatMessage(
              id: 'm$i',
              chatId: 'c1',
              senderId: 'u-c1',
              content: i == 3 ? 'الاجتماع يوم الخميس' : 'رسالة $i',
              seq: i,
              createdAt: DateTime(2026, 12, 31, 10, i),
            ),
        ],
      },
    );
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: _me),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('chat_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'الخميس');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    // نص النتيجة بيتلوّن بالكلمة، فبيترسم RichText مش Text.
    final Finder hit =
        find.textContaining('الاجتماع يوم الخميس', findRichText: true);
    expect(hit, findsWidgets, reason: 'نتيجة الرسالة ظاهرة');
    await tester.tap(hit.last);
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget,
        reason: 'دوس النتيجة لازم يفتح المحادثة');
    expect(tester.takeException(), isNull);
    await _drain(tester);
  });

  testWidgets('قراءة الكل: المحادثات اللي بعد أول صفحة بتتعلم مقروءة؟',
      (WidgetTester tester) async {
    // ٥٥ محادثة = صفحة أولى ٥٠ + ٥ في الصفحة التانية.
    // غير مقروء: واحدة في الصفحة الأولى وواحدة في التانية.
    final List<ChatSummary> chats = <ChatSummary>[
      for (var i = 0; i < 55; i++)
        _chat(
          id: 'c$i',
          name: 'محادثة $i',
          minutesAgo: i,
          unread: (i == 0 || i == 52) ? 4 : 0,
        ),
    ];
    final _ReadRepo repo = _ReadRepo(chats: chats);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: _me),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تعليم كل الدردشات كمقروءة'));
    await tester.pumpAndSettle();

    // ignore: avoid_print
    print('DIAG read=${repo.readChats}');
    expect(repo.readChats, contains('c0'),
        reason: 'المحادثة غير المقروءة في الصفحة الأولى لازم تتعلم');
    expect(repo.readChats, contains('c52'),
        reason: 'المحادثة غير المقروءة اللي بعد أول صفحة لازم تتعلم كمان');
    await _drain(tester);
  });
}
