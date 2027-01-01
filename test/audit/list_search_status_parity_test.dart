// تدقيق سلوك: القائمة والبحث والحالة.
//
// كل مسار بيتشغّل من الواجهة الحقيقية، والدليل إما نداء راح للريبو أو حاجة
// المستخدم شايفها بعينه (أيقونة، عدّاد، شارة، صف).
//
// فخاخ:
//  • التوست بيعوم فوق آخر رسالة وبيمنع الضغط — استنى ٥-٦ ثواني قبل أي لمس.
//  • قائمة المحادثة بتقرا الرايات (كتم/دبوس/أرشفة) من `loadChatFlags`،
//    فالفيكستشر لازم يحطها في `repo.chatFlags` قبل فتح الشاشة.
//  • البحث جوه المحادثة بيدخل من زرار الهيدر «دوّر في المحادثة»، مش من شيت.
//
// بيتشغل بـ: flutter test test/audit/list_search_status_parity_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_search_bar.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/features/status/status_page.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';
import '../fake_status_repository.dart';

Widget _wrap(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: child,
    );

Future<void> _idle(WidgetTester tester, {int frames = 10}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

ChatMemberInfo _member(String id, String name, ChatRole role) =>
    ChatMemberInfo(
        userId: id, role: role, username: id, displayName: name);

/// محادثة فردية: عنوانها اسم الطرف التاني.
ChatSummary _direct({
  String id = 'chat-1',
  String friendId = 'friend',
  String friendName = 'سارة',
  int unread = 0,
  int disappearing = 0,
  String last = 'آخر رسالة',
}) =>
    ChatSummary(
      id: id,
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 5,
      unreadCount: unread,
      disappearingSeconds: disappearing,
      lastMessageText: last,
      lastMessageAt: DateTime.now(),
      members: <ChatMemberInfo>[
        _member('me', 'عبدالله', ChatRole.owner),
        _member(friendId, friendName, ChatRole.member),
      ],
    );

ChatSummary _group({String id = 'group-1', int unread = 0}) => ChatSummary(
      id: id,
      type: ChatType.group,
      title: 'الشلة',
      myRole: ChatRole.owner,
      seq: 4,
      unreadCount: unread,
      lastMessageText: 'أهلاً بيكم',
      lastMessageAt: DateTime.now(),
      members: <ChatMemberInfo>[
        _member('me', 'عبدالله', ChatRole.owner),
        _member('friend', 'سارة', ChatRole.member),
      ],
    );

Future<FakeRepository> _openList(
  WidgetTester tester, {
  required List<ChatSummary> chats,
  Map<String, ChatFlags> flags = const <String, ChatFlags>{},
}) async {
  final FakeRepository repo = FakeRepository(
    chats: chats,
    messages: <String, List<ChatMessage>>{
      for (final ChatSummary c in chats) c.id: <ChatMessage>[],
    },
  );
  repo.chatFlags.addAll(flags);
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(ChatListScreen(
    repository: repo,
    auth: AuthService(),
    me: repo.me,
  )));
  await tester.pumpAndSettle();
  await _idle(tester, frames: 4);
  return repo;
}

void _verdict(String behavior, String token, String detail) {
  // ignore: avoid_print
  print('A3L|$behavior|$token|$detail');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ───────────────────────── صف المحادثة ─────────────────────────

  testWidgets('أيقونة المؤقّت: بترسم للمحادثة اللي فيها رسايل مختفية',
      (tester) async {
    await _openList(tester, chats: <ChatSummary>[
      _direct(id: 'chat-1', disappearing: 86400),
      _direct(id: 'chat-2', friendId: 'khaled', friendName: 'خالد'),
    ]);
    expect(find.byKey(const Key('chat-timer-chat-1')), findsOneWidget,
        reason: 'المؤقّت مش ظاهر على محادثة الرسايل المختفية');
    expect(find.byKey(const Key('chat-timer-chat-2')), findsNothing,
        reason: 'المؤقّت ظاهر على محادثة مفيهاش اختفاء');
    expect(find.byTooltip('الرسايل بتختفي بعد ٢٤ ساعة'), findsOneWidget,
        reason: 'التلميح مش بيقول المدة');
    _verdict('أيقونة المؤقّت', 'شغال', 'بتظهر مع اختفاء ٢٤ ساعة وبس');
  });

  testWidgets('الكتم: أيقونة الكتم جنب الوقت', (tester) async {
    await _openList(
      tester,
      chats: <ChatSummary>[
        _direct(id: 'chat-1'),
        _direct(id: 'chat-2', friendId: 'khaled', friendName: 'خالد'),
      ],
      flags: <String, ChatFlags>{
        'chat-1': ChatFlags(mutedUntil: DateTime.now().add(const Duration(hours: 8))),
      },
    );
    expect(find.byKey(const Key('chat-muted-chat-1')), findsOneWidget,
        reason: 'أيقونة الكتم مش ظاهرة على المحادثة المكتومة');
    expect(find.byKey(const Key('chat-muted-chat-2')), findsNothing,
        reason: 'أيقونة الكتم ظاهرة على محادثة مش مكتومة');
    _verdict('الكتم في سطر الوقت', 'شغال', 'الأيقونة على المكتومة بس');
  });

  testWidgets('شارة غير المقروء: الرقم و«٩٩+»', (tester) async {
    await _openList(tester, chats: <ChatSummary>[
      _direct(id: 'chat-1', unread: 3),
      _direct(id: 'chat-2', friendId: 'khaled', friendName: 'خالد', unread: 120),
    ]);
    expect(find.text('٣'), findsOneWidget, reason: 'عدّاد ٣ مش ظاهر');
    expect(find.text('٩٩+'), findsOneWidget,
        reason: 'العدّاد فوق ٩٩ مش مكتوب «٩٩+»');
    _verdict('شارة غير المقروء', 'شغال', '٣ و«٩٩+» زي واتساب');
  });

  testWidgets('شارة الدبوس: بترسم على المثبّتة بس', (tester) async {
    await _openList(
      tester,
      chats: <ChatSummary>[
        _direct(id: 'chat-1'),
        _direct(id: 'chat-2', friendId: 'khaled', friendName: 'خالد'),
      ],
      flags: <String, ChatFlags>{
        'chat-1': ChatFlags(pinnedAt: DateTime.now()),
      },
    );
    expect(find.byIcon(Icons.push_pin_rounded), findsOneWidget,
        reason: 'الدبوس مش ظاهر على المحادثة المثبّتة');
    _verdict('شارة الدبوس', 'شغال', 'دبوس واحد على المثبّتة');
  });

  // ───────────────────────── الشرائح ─────────────────────────

  testWidgets('شرائح الفلتر: عدّادات بتتحسب من القايمة', (tester) async {
    await _openList(tester, chats: <ChatSummary>[
      _group(unread: 2),
      _direct(id: 'chat-1', unread: 1),
      _direct(id: 'chat-2', friendId: 'khaled', friendName: 'خالد'),
    ]);
    expect(find.text('غير مقروءة ٣'), findsOneWidget,
        reason: 'عدّاد غير المقروء مش ٣');
    expect(find.text('المجموعات ١'), findsOneWidget,
        reason: 'عدّاد المجموعات مش ١');
    expect(find.text('المفضلة'), findsOneWidget,
        reason: 'شريحة المفضلة الفاضية المفروض تظهر بلا عدّاد');

    await tester.tap(find.text('المجموعات ١'));
    await tester.pumpAndSettle();
    expect(find.text('الشلة'), findsOneWidget, reason: 'المجموعة اختفت بالفلتر');
    expect(find.text('خالد'), findsNothing,
        reason: 'محادثة فردية فضلت ظاهرة في فلتر المجموعات');

    await tester.tap(find.text('الكل'));
    await tester.pumpAndSettle();
    expect(find.text('خالد'), findsOneWidget, reason: 'الرجوع لـ«الكل» مارجّعش');
    _verdict('شرائح الفلتر والعدّادات', 'شغال',
        'عدّادات ٣/١ والفلتر بيقصّ القايمة');
  });

  // ───────────────────────── بحث القايمة ─────────────────────────

  testWidgets('بحث القايمة: بالاسم وبآخر رسالة', (tester) async {
    await _openList(tester, chats: <ChatSummary>[
      _group(),
      _direct(id: 'chat-1', friendId: 'khaled', friendName: 'خالد', last: 'فاتورة الكهربا'),
    ]);
    await tester.tap(find.byKey(const Key('chat_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'الشلة');
    await tester.pumpAndSettle();
    expect(find.textContaining('أهلاً بيكم'), findsOneWidget,
        reason: 'البحث بالاسم مالقاش المحادثة');
    expect(find.textContaining('فاتورة الكهربا'), findsNothing,
        reason: 'نتيجة مش مطابقة فضلت');

    await tester.enterText(find.byType(TextField).first, 'الكهربا');
    await tester.pumpAndSettle();
    expect(find.textContaining('فاتورة الكهربا'), findsOneWidget,
        reason: 'البحث في نص آخر رسالة مالقاش');
    expect(find.textContaining('أهلاً بيكم'), findsNothing,
        reason: 'نتيجة قديمة فضلت بعد تغيير الكلمة');
    _verdict('بحث القايمة', 'شغال', 'بالاسم وبآخر رسالة');
  });

  // ───────────────────────── بحث المحادثة ─────────────────────────

  Future<FakeRepository> openChatSearch(WidgetTester tester) async {
    final ChatSummary chat = _direct(id: 'chat-1');
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[chat],
      messages: <String, List<ChatMessage>>{
        chat.id: <ChatMessage>[
          message(
            id: 'm1',
            chatId: chat.id,
            seq: 1,
            content: 'كلمة قديمة',
            senderId: 'friend',
            createdAt: DateTime.now().subtract(const Duration(days: 10)),
          ),
          message(
            id: 'm2',
            chatId: chat.id,
            seq: 2,
            content: 'كلمة جديدة',
            senderId: 'friend',
            createdAt: DateTime.now().subtract(const Duration(hours: 1)),
          ),
        ],
      },
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(ChatScreen(
      repository: repo,
      me: repo.me,
      chat: chat,
    )));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }
    // البحث بقى في قائمة ⋮ ببند اسمه «بحث»، مش أيقونة في الهيدر. التست
    // كان بيدوّر على «بحث في المحادثة» — اسم قديم مش موجود في الكود،
    // فكان بيفشل عند الفتح قبل ما يوصل للفلتر أو للأسهم.
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('chat_menu_search')));
    await tester.pumpAndSettle();
    expect(find.byType(ChatSearchBar), findsOneWidget,
        reason: 'وضع البحث مافتحش');
    await tester.enterText(
        find.descendant(
            of: find.byType(ChatSearchBar), matching: find.byType(TextField)),
        'كلمة');
    await tester.pumpAndSettle();
    await _idle(tester, frames: 6);
    return repo;
  }

  testWidgets('فلتر «تاريخ» في بحث المحادثة', (tester) async {
    await openChatSearch(tester);
    expect(find.text('١ من ٢'), findsOneWidget,
        reason: 'العدّاد الابتدائي مش «١ من ٢»');
    await tester.tap(find.text('٧ أيام'));
    await tester.pumpAndSettle();
    await _idle(tester, frames: 6);
    expect(find.text('١ من ١'), findsOneWidget,
        reason: 'فلتر التاريخ ماقصّش النتيجة القديمة');
    _verdict('فلتر «تاريخ» في بحث المحادثة', 'شغال',
        '«٧ أيام» قصّت النتيجة القديمة (٢ → ١)');
  });

  testWidgets('تنقل الأسهم بين النتائج', (tester) async {
    await openChatSearch(tester);
    expect(find.text('١ من ٢'), findsOneWidget, reason: 'العدّاد الابتدائي غلط');
    await tester.tap(find.byTooltip('النتيجة اللي تحت'));
    await tester.pumpAndSettle();
    expect(find.text('٢ من ٢'), findsOneWidget,
        reason: 'السهم اللي تحت ماحرّكش النتيجة');
    await tester.tap(find.byTooltip('النتيجة اللي فوق'));
    await tester.pumpAndSettle();
    expect(find.text('١ من ٢'), findsOneWidget,
        reason: 'السهم اللي فوق مارجّعش للنتيجة الأولى');
    _verdict('تنقل الأسهم بين النتائج', 'شغال', 'العدّاد بيتحرك مع السهمين');
  });

  // ───────────────────────── الحالة ─────────────────────────

  // ملاحظة: شريط الحالات فوق القايمة بقى كود ميّت (`trayCount = 0` في
  // `chat_list_screen.dart:3024`)، والحالات بقت تبويب «التحديثات»
  // (`StatusPage`). فالتدقيق هنا على الصفحة اللي المستخدم بيشوفها فعلًا.

  FakeStatusRepository feedWithStatuses({bool mine = true}) {
    final DateTime now = DateTime.now();
    return FakeStatusRepository(
      feed: StatusFeed(
        items: <StatusItem>[
          if (mine)
            StatusItem(
              id: 'st-mine',
              userId: 'me',
              kind: 'text',
              text: 'حالة النهاردة',
              createdAt: now.subtract(const Duration(minutes: 5)),
              expiresAt: now.add(const Duration(hours: 23)),
            ),
          StatusItem(
            id: 'st-sara',
            userId: 'friend',
            kind: 'text',
            text: 'حالة سارة',
            createdAt: now.subtract(const Duration(minutes: 20)),
            expiresAt: now.add(const Duration(hours: 23)),
          ),
        ],
        authors: const <String, StatusAuthor>{
          'me': StatusAuthor(id: 'me', displayName: 'عبدالله'),
          'friend': StatusAuthor(id: 'friend', displayName: 'سارة'),
        },
        mySeenIds: const <String>{},
      ),
    );
  }

  Future<AppUser> openStatusPage(
    WidgetTester tester,
    FakeStatusRepository status,
  ) async {
    final FakeRepository repo = FakeRepository();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(Scaffold(
      body: StatusPage(
        repository: status,
        me: repo.me,
      ),
    )));
    await tester.pumpAndSettle();
    return repo.me;
  }

  testWidgets('التحديثات: حالتي + حالة جديدة والدوس بيفتح العارض',
      (tester) async {
    await openStatusPage(tester, feedWithStatuses());
    expect(find.text('حالتي'), findsOneWidget, reason: 'صف «حالتي» مش موجود');
    expect(find.text('اضغط عشان تشوف حالتك'), findsOneWidget,
        reason: 'الصف مش عارف إن عندي حالة');
    expect(find.text('التحديثات'), findsOneWidget, reason: 'قسم التحديثات مش موجود');
    expect(find.text('سارة'), findsOneWidget, reason: 'حالة صاحبي مش ظاهرة');
    await tester.tap(find.text('سارة'));
    // مش pumpAndSettle: العارض بيقدّم الحالة بعد ثواني، والساعة بتتحرك
    // مع pumpAndSettle فالشاشة كانت بتقفل قبل ما نتأكد إنها فتحت.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: 'الدوس على الحالة مافتحش العارض');
    _verdict('تبويب التحديثات', 'شغال',
        'حالتي + حالة جديدة + العارض بيفتح');
  });

  testWidgets('التحديثات: من غير حالات بيدعو للإضافة', (tester) async {
    final FakeStatusRepository status = FakeStatusRepository();
    await openStatusPage(tester, status);
    expect(find.text('إضافة حالة'), findsOneWidget,
        reason: 'صف «حالتي» مش بيدعو للإضافة وهو فاضي');
    expect(find.textContaining('مفيش تحديثات من جهات اتصالك'), findsOneWidget,
        reason: 'الحالة الفاضية مش موضّحة');
    await tester.tap(find.text('إضافة حالة'));
    await tester.pumpAndSettle();
    expect(find.byType(StatusComposerScreen), findsOneWidget,
        reason: 'الإضافة مافتحتش شاشة النشر');
    _verdict('التحديثات (فاضي)', 'شغال',
        'دعوة «إضافة حالة» بتفتح شاشة النشر');
  });
}
