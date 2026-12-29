import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// شرائح فلتر قائمة المحادثات: الكل / غير مقروءة / المجموعات.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _direct(String id, String uid, String name, String preview,
        {int unread = 0}) =>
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
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: uid,
            role: ChatRole.member,
            username: name,
            displayName: name),
      ],
      lastMessageText: preview,
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: uid,
      unreadCount: unread,
    );

ChatSummary _group() => ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: 'الفريق',
      myRole: ChatRole.owner,
      seq: 5,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'sara',
            role: ChatRole.member,
            username: 'سارة',
            displayName: 'سارة'),
      ],
      lastMessageText: 'اجتماع بكرة',
      lastMessageAt: DateTime(2026, 12, 24, 1, 0),
      lastSenderId: 'sara',
    );

Future<FakeRepository> _pump(WidgetTester tester,
    {List<ChatSummary>? chats}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(me: _me, chats: chats ??
      <ChatSummary>[
        _direct('c1', 'sara', 'سارة', 'تمام', unread: 2),
        _direct('c2', 'mona', 'منى', 'ابعتلي الملف'),
        _group(),
      ]);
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


/// فتح شيت خيارات المحادثة: الضغطة المطولة بقت بتبدأ تحديد متعدد،
/// فالشيت المفرد بقى ورا ⋮ اللي في شريط التحديد (مع صف واحد).
Future<void> _openChatSheet(WidgetTester tester, String name) async {
  await tester.longPress(find.text(name));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('خيارات المحادثة'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('F1 الشرائح التلاتة موجودة', (WidgetTester tester) async {
    await _pump(tester);
    expect(find.text('الكل'), findsOneWidget);
    expect(find.textContaining('غير مقروءة'), findsOneWidget);
    expect(find.textContaining('المجموعات'), findsOneWidget);
  });

  testWidgets('F2 «غير مقروءة» بتعرض اللي عليه شارة بس',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.textContaining('غير مقروءة'));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsOneWidget);
    expect(find.text('منى'), findsNothing);
    expect(find.text('الفريق'), findsNothing);
  });

  testWidgets('F3 «المجموعات» بتعرض الجروبات بس',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.textContaining('المجموعات'));
    await tester.pumpAndSettle();
    expect(find.text('الفريق'), findsOneWidget);
    expect(find.text('سارة'), findsNothing);
  });

  testWidgets('F4 «الكل» بترجّع كل حاجة', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.textContaining('غير مقروءة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الكل'));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsOneWidget);
    expect(find.text('منى'), findsOneWidget);
    expect(find.text('الفريق'), findsOneWidget);
  });

  testWidgets('F5 صف الأرشيف بيظهر ويختفي مع الأرشفة',
      (WidgetTester tester) async {
    await _pump(tester);
    expect(find.text('المؤرشفة'), findsNothing, reason: 'مفيش مؤرشف لسه');
    await _openChatSheet(tester, 'منى');
    // الليبل في الكود «أرشفة الدردشة» (`chat_list_screen.dart:873`)؛ التست
    // كان بيدوّر على «أرشفة» فبيفشل عند اللمسة قبل ما يوصل لصف الأرشيف.
    await tester.tap(find.text('أرشفة الدردشة'));
    await tester.pumpAndSettle();
    expect(find.text('المؤرشفة'), findsOneWidget,
        reason: 'الصف ظهر بعد الأرشفة (مش مربوط بحالة وقت الفتح)');
  });
}
