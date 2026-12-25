import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/group_name_screen.dart';
import 'package:messenger/features/chat/new_group_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// `⋮` في معلومات المجموعة (فريم `g_200`) وشاشة تعديل الاسم (`g_074`).

const AppUser _meUser = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatMemberInfo _m(String id, ChatRole role, String name) => ChatMemberInfo(
      userId: id,
      role: role,
      username: id,
      displayName: name,
    );

ChatSummary _group({ChatRole myRole = ChatRole.admin}) => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: myRole,
      seq: 12,
      members: <ChatMemberInfo>[
        _m('owner', ChatRole.owner, 'سارة'),
        _m('me', myRole, 'عبدالله'),
        _m('omar', ChatRole.member, 'عمر'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
    );

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<FakeRepository> open(
    WidgetTester tester, {
    ChatRole myRole = ChatRole.admin,
  }) async {
    final chat = _group(myRole: myRole);
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: chat,
      me: _meUser,
    )));
    await tester.pumpAndSettle();
    return repo;
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('group-info-more')));
    await tester.pumpAndSettle();
  }

  testWidgets('الأدمن: المنيو فيه تعديل الاسم والوصف ومجموعة مشابهة',
      (tester) async {
    await open(tester);
    await openMenu(tester);

    expect(find.text('تعديل الاسم'), findsOneWidget);
    expect(find.text('تعديل الوصف'), findsOneWidget);
    expect(find.text('إنشاء مجموعة مشابهة'), findsOneWidget);
    // «نقل الدردشة» مش موجودة: مفيش نقل محادثة في التطبيق.
    expect(find.text('نقل الدردشة'), findsNothing);
  });

  testWidgets('عضو عادي: مفيش تعديل اسم ولا وصف', (tester) async {
    await open(tester, myRole: ChatRole.member);
    await openMenu(tester);

    expect(find.text('تعديل الاسم'), findsNothing);
    expect(find.text('تعديل الوصف'), findsNothing);
    expect(find.text('إنشاء مجموعة مشابهة'), findsOneWidget);
  });

  testWidgets('تعديل الاسم: شاشة كاملة، الحفظ بينادي renameChat',
      (tester) async {
    final repo = await open(tester);
    await openMenu(tester);
    await tester.tap(find.text('تعديل الاسم'));
    await tester.pumpAndSettle();

    expect(find.byType(GroupNameScreen), findsOneWidget);
    expect(find.text('اسم المجموعة'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'شلة الشغل ٢');
    await tester.pump();
    await tester.tap(find.text('موافق'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('renameChat:group-1:شلة الشغل ٢'));
    // الاسم الجديد بان في الهيدر على طول.
    expect(find.text('شلة الشغل ٢'), findsWidgets);
  });

  testWidgets('تعديل الاسم: إلغاء مش بينادي السيرفر', (tester) async {
    final repo = await open(tester);
    await openMenu(tester);
    await tester.tap(find.text('تعديل الاسم'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'اسم تاني');
    await tester.pump();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('renameChat')), isEmpty);
  });

  testWidgets('إنشاء مجموعة مشابهة: الأعضاء الحاليين بيبدأوا مختارين',
      (tester) async {
    await open(tester);
    await openMenu(tester);
    await tester.tap(find.text('إنشاء مجموعة مشابهة'));
    await tester.pumpAndSettle();

    expect(find.byType(NewGroupScreen), findsOneWidget);
    // سارة وعمر مختارين، وأنا مش من ضمن الشرائح.
    expect(find.text('سارة'), findsWidgets);
    expect(find.text('عمر'), findsWidgets);
  });
}
