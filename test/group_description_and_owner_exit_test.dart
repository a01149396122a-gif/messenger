import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// إصلاحين من فحص السلوك:
/// ١) صف وصف المجموعة للعضو العادي: كان سهم ‹ وضغطة ميتة.
/// ٢) المالك الوحيد: صف الخروج كان مخفي بدل ما يتعطّل ويشرح.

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

ChatSummary _group({
  ChatRole myRole = ChatRole.member,
  List<ChatMemberInfo>? members,
}) =>
    ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: myRole,
      seq: 12,
      members: members ??
          <ChatMemberInfo>[
            _m('owner', ChatRole.owner, 'سارة'),
            _m('me', myRole, 'عبدالله'),
            _m('omar', ChatRole.member, 'عمر'),
          ],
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
    WidgetTester tester,
    ChatSummary chat, {
    String? description,
  }) async {
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    if (description != null) repo.descriptions['group-1'] = description;
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: chat,
      me: _meUser,
    )));
    await tester.pumpAndSettle();
    return repo;
  }

  Finder tab(String label) => find.descendant(
        of: find.byType(TabBar),
        matching: find.text(label),
      );

  /// تاب الإعدادات: الخروج انتقل هناك زي واتساب.
  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(tab('الإعدادات'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('عضو عادي + وصف موجود: بيقراه في حوار ومفيش تعديل',
      (tester) async {
    final repo = await open(tester, _group(), description: 'شغل المكتب');

    // الوصف بقى تحت اسم المجموعة في الهيدر (زي واتساب)، مش صف في كارت.
    expect(find.text('شغل المكتب'), findsOneWidget);

    await tester.tap(find.text('شغل المكتب'));
    await tester.pumpAndSettle();

    // حوار قراءة: النص كامل، ومفيش حقل كتابة ولا زرار حفظ.
    expect(find.text('شغل المكتب'), findsWidgets);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('حفظ'), findsNothing);
    expect(find.text('تمام'), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('setChatDescription')), isEmpty);

    await tester.tap(find.text('تمام'));
    await tester.pumpAndSettle();
  });

  testWidgets('عضو عادي + مفيش وصف: مفيش سهم ومفيش ضغطة', (tester) async {
    final repo = await open(tester, _group());

    // العضو مش بيشوف لينك «إضافة وصف للمجموعة» أصلًا.
    expect(find.text('إضافة وصف للمجموعة'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(repo.calls.where((c) => c.startsWith('chatDescription')), isNotEmpty);
  });

  testWidgets('مالك وحيد: صف الخروج ظاهر معطّل ومفسّر', (tester) async {
    final chat = _group(
      myRole: ChatRole.owner,
      members: <ChatMemberInfo>[
        _m('me', ChatRole.owner, 'عبدالله'),
        _m('omar', ChatRole.member, 'عمر'),
      ],
    );
    final repo = await open(tester, chat);
    await openSettings(tester);

    expect(find.text('مغادرة المجموعة'), findsOneWidget);
    expect(find.text('انت الأدمن الوحيد — عيّن أدمن تاني الأول'), findsOneWidget);

    // صف الإشعارات زوّد طول تاب الإعدادات، فبنتأكد إن صف الخروج ظاهر.
    await tester.ensureVisible(find.text('مغادرة المجموعة'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('مغادرة المجموعة'));
    await tester.pumpAndSettle();
    // معطّل: مفيش حوار تأكيد ومفيش نداء خروج.
    expect(find.byType(AlertDialog), findsNothing);
    expect(repo.calls.where((c) => c.startsWith('leaveChat')), isEmpty);
  });

  testWidgets('مالك مش وحيد: الخروج شغال والشرح عادي', (tester) async {
    final chat = _group(
      myRole: ChatRole.admin,
      members: <ChatMemberInfo>[
        _m('owner', ChatRole.owner, 'سارة'),
        _m('me', ChatRole.admin, 'عبدالله'),
      ],
    );
    final repo = await open(tester, chat);
    await openSettings(tester);

    expect(find.text('هتفضل تقدر ترجع لو حد ضافك'), findsOneWidget);
    // صف الإشعارات زوّد طول تاب الإعدادات، فبنتأكد إن صف الخروج ظاهر.
    await tester.ensureVisible(find.text('مغادرة المجموعة'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('مغادرة المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اخرج'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('leaveChat:group-1'));
  });
}
