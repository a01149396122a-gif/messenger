import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/features/status/status_page.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// مداخل الحالات: الشريط فوق قائمة المحادثات، وعارض الحالة، و«حالتي» بعد
/// النشر.
///
/// الشريط كان `const int trayCount = 0` في `chat_list_screen.dart`، فكل
/// الفرع اللي بيرسمه كان كود ميّت. الاختبارات هنا بتقيس السلوك من برّه:
/// الشريط بيظهر جوه القايمة، وبيعرض حالات الناس، وكل لمسة بتعمل اللي
/// المفروض.
const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

final DateTime _now = DateTime.now();

StatusFeed _feed({bool mine = false}) => StatusFeed(
      items: <StatusItem>[
        if (mine)
          StatusItem(
            id: 'st-mine',
            userId: 'me',
            kind: 'text',
            text: 'حالتي القديمة',
            createdAt: _now.subtract(const Duration(minutes: 5)),
            expiresAt: _now.add(const Duration(hours: 23)),
          ),
        StatusItem(
          id: 'st-basem',
          userId: 'basem',
          kind: 'text',
          text: 'حالة باسم',
          createdAt: _now.subtract(const Duration(minutes: 20)),
          expiresAt: _now.add(const Duration(hours: 23)),
        ),
        StatusItem(
          id: 'st-karim',
          userId: 'karim',
          kind: 'text',
          text: 'حالة كريم',
          createdAt: _now.subtract(const Duration(hours: 2)),
          expiresAt: _now.add(const Duration(hours: 22)),
        ),
      ],
      authors: <String, StatusAuthor>{
        'me': const StatusAuthor(id: 'me', displayName: 'عبدالله'),
        'basem': const StatusAuthor(id: 'basem', displayName: 'باسم'),
        'karim': const StatusAuthor(id: 'karim', displayName: 'كريم'),
      },
      mySeenIds: const <String>{'st-karim'},
    );

ChatSummary _chat() => ChatSummary(
      id: 'c1',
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
        const ChatMemberInfo(
          userId: 'sara',
          role: ChatRole.member,
          username: 'sara',
          displayName: 'سارة',
        ),
      ],
      lastMessageText: 'تمام، نتقابل الساعة ٧',
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: 'sara',
      unreadCount: 0,
    );

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

Future<void> _pumpChatList(
  WidgetTester tester,
  FakeStatusRepository statuses,
) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(ChatListScreen(
    repository: FakeRepository(
      me: _me,
      chats: <ChatSummary>[_chat()],
    ),
    auth: AuthService(),
    me: _me,
    statusRepository: statuses,
  )));
  await tester.pumpAndSettle();
}

Future<void> _pumpPage(
  WidgetTester tester,
  FakeStatusRepository statuses,
) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(Scaffold(
    body: StatusPage(repository: statuses, me: _me),
  )));
  await tester.pumpAndSettle();
}

/// العارض بيقدّم الحالة بعد ثواني، فـ`pumpAndSettle` بيقفل الشاشة قبل ما
/// نتأكد إنها فتحت. بنقدّم فريمات محدودة بدل الانتظار الكامل.
Future<void> _openFrames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// سيرفر بيقرا الحالة اللي اتنشرت مرة واحدة بس (فحص الكومبوزر)، وبعدها
/// بيرجّع قايمة أقدم — نفس اللي بيحصل لما قراءة القايمة تتأخر لحظة بعد
/// النشر. ده اللي كان بيخلي «حالتي» تفتح كومبوزر فاضي بدل العارض.
class _LaggingFeed extends FakeStatusRepository {
  _LaggingFeed({required StatusFeed feed}) : super(feed: feed);

  StatusItem? _pending;

  @override
  Future<StatusItem> publishText({
    required String text,
    required int backgroundColor,
  }) async {
    final StatusItem item = await super.publishText(
      text: text,
      backgroundColor: backgroundColor,
    );
    _pending = item;
    return item;
  }

  @override
  Future<StatusFeed> loadFeed() async {
    final StatusFeed base = await super.loadFeed();
    final StatusItem? pending = _pending;
    if (pending == null) return base;
    _pending = null;
    return StatusFeed(
      items: <StatusItem>[...base.items, pending],
      authors: <String, StatusAuthor>{
        ...base.authors,
        'me': const StatusAuthor(id: 'me', displayName: 'عبدالله'),
      },
      mySeenIds: base.mySeenIds,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('شريط الحالات موصول بقايمة المحادثات وبيرسم حالات الناس',
      (WidgetTester tester) async {
    await _pumpChatList(tester, FakeStatusRepository(feed: _feed()));

    expect(find.byType(StatusTray), findsOneWidget,
        reason: 'شريط الحالات مش موجود فوق قايمة المحادثات');
    expect(find.text('باسم'), findsOneWidget,
        reason: 'حالة باسم مش في الشريط');
    expect(find.text('كريم'), findsOneWidget,
        reason: 'حالة كريم مش في الشريط');
    // قايمة المحادثات نفسها لسه شغالة تحت الشريط.
    expect(find.text('سارة'), findsOneWidget,
        reason: 'الشريط داس على القايمة');
  });

  testWidgets('الدوس على خانة في الشريط بيفتح عارض صاحبها',
      (WidgetTester tester) async {
    await _pumpChatList(tester, FakeStatusRepository(feed: _feed()));

    await tester.tap(find.text('باسم'));
    await _openFrames(tester);

    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: 'الدوس على خانة باسم مافتحش العارض');
    expect(find.text('حالة باسم'), findsOneWidget,
        reason: 'العارض فتح على حالة تانية');
  });

  testWidgets('الضغط المطول في الشريط بيفتح خيارات (عرض وكتم)',
      (WidgetTester tester) async {
    await _pumpChatList(tester, FakeStatusRepository(feed: _feed()));

    await tester.longPress(find.text('باسم'));
    await tester.pumpAndSettle();

    expect(find.text('عرض حالة باسم'), findsOneWidget,
        reason: 'الضغط المطول مافتحش خيارات');
    expect(find.text('كتم حالات باسم'), findsOneWidget,
        reason: 'خيار الكتم مش موجود');
  });

  testWidgets('زرار + في الشريط بيفتح شاشة النشر', (WidgetTester tester) async {
    await _pumpChatList(tester, FakeStatusRepository(feed: _feed()));

    final Finder add = find.descendant(
      of: find.byType(StatusTray),
      matching: find.byIcon(Icons.add_rounded),
    );
    expect(add, findsOneWidget, reason: 'زرار + مش في الشريط');

    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(find.byType(StatusComposerScreen), findsOneWidget,
        reason: 'زرار + مافتحش شاشة النشر');
  });

  testWidgets('العارض: «إضافة حالة جديدة» بيفتح النشر مش بيقفل وخلاص',
      (WidgetTester tester) async {
    await _pumpPage(tester, FakeStatusRepository(feed: _feed(mine: true)));

    await tester.tap(find.text('حالتي'));
    await _openFrames(tester);
    expect(find.byType(StatusViewerScreen), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await _openFrames(tester);
    expect(find.text('إضافة حالة جديدة'), findsOneWidget,
        reason: 'بند «إضافة حالة جديدة» مش في القائمة');

    await tester.tap(find.text('إضافة حالة جديدة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(StatusViewerScreen), findsNothing,
        reason: 'العارض فضل مفتوح');
    expect(find.byType(StatusComposerScreen), findsOneWidget,
        reason: '«إضافة حالة جديدة» قفل العارض من غير ما يفتح النشر');
  });

  testWidgets('بعد النشر: «حالتي» بتفتح عارض الحالة المنشورة مش كومبوزر فاضي',
      (WidgetTester tester) async {
    await _pumpPage(tester, _LaggingFeed(feed: _feed()));

    await tester.tap(find.text('إضافة حالة'));
    await tester.pumpAndSettle();
    expect(find.byType(StatusComposerScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'حالة جديدة');
    await tester.pump();
    await tester.tap(find.text('نشر'));
    await tester.pumpAndSettle();

    expect(find.byType(StatusComposerScreen), findsNothing,
        reason: 'شاشة النشر ماقفلتش بعد النشر');
    expect(find.text('اضغط عشان تشوف حالتك'), findsOneWidget,
        reason: 'صف «حالتي» مش عارف إن فيه حالة بعد النشر');

    await tester.tap(find.text('حالتي'));
    await _openFrames(tester);

    expect(find.byType(StatusComposerScreen), findsNothing,
        reason: '«حالتي» فتحت كومبوزر جديد فاضي بدل العارض');
    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: '«حالتي» مافتحتش عارض الحالة المنشورة');
  });

  testWidgets('الشريط: بعد النشر «حالتي» بتفتح العارض مش كومبوزر',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(Scaffold(
      body: StatusTray(repository: _LaggingFeed(feed: _feed()), me: _me),
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.text('إضافة حالة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'حالة من الشريط');
    await tester.pump();
    await tester.tap(find.text('نشر'));
    await tester.pumpAndSettle();

    expect(find.text('حالتي'), findsOneWidget,
        reason: 'خانة «حالتي» فضلت «إضافة حالة» بعد النشر');

    await tester.tap(find.text('حالتي'));
    await _openFrames(tester);

    expect(find.byType(StatusComposerScreen), findsNothing,
        reason: '«حالتي» في الشريط فتحت كومبوزر فاضي');
    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: '«حالتي» في الشريط مافتحتش العارض');
  });
}
