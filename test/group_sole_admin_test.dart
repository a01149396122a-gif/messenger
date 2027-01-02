// المشرف الوحيد: واتساب بتمنع إنه ينزّل نفسه أو يخرج من غير ما يعيّن مشرف
// تاني، وبتقول السبب. قبل كده التطبيق كان بيسيبه يدوس ويستنى نداء السيرفر
// ويرجعله خطأ مترجم — وده بيبان للمستخدم كـ«الزرار مش شغال».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'group_rows_test_utils.dart';

const ChatMemberInfo _me = ChatMemberInfo(
  userId: 'me',
  role: ChatRole.admin,
  username: 'abdullah',
  displayName: 'عبدالله',
);
const ChatMemberInfo _saraOwner = ChatMemberInfo(
  userId: 'owner',
  role: ChatRole.owner,
  username: 'sara',
  displayName: 'سارة',
);
const ChatMemberInfo _omar = ChatMemberInfo(
  userId: 'u3',
  role: ChatRole.member,
  username: 'omar',
  displayName: 'عمر',
);
const ChatMemberInfo _halaAdmin = ChatMemberInfo(
  userId: 'u4',
  role: ChatRole.admin,
  username: 'hala',
  displayName: 'هالة',
);

ChatSummary _group(List<ChatMemberInfo> members) => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.admin,
      seq: 12,
      members: members,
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

Future<FakeRepository> _open(
  WidgetTester tester,
  List<ChatMemberInfo> members,
) async {
  final ChatSummary chat = _group(members);
  final FakeRepository repo = FakeRepository(chats: <ChatSummary>[chat]);
  await tester.pumpWidget(_app(GroupInfoScreen(
    repository: repo,
    chat: chat,
    me: const AppUser(
      id: 'me',
      username: 'abdullah',
      displayName: 'عبدالله',
      onboarded: true,
    ),
  )));
  await tester.pumpAndSettle();
  return repo;
}

/// يدوس «مغادرة المجموعة» في تاب الإعدادات، وبعدها «خروج» في حوار التأكيد.
Future<void> _tryLeave(WidgetTester tester) async {
  await tester.tap(find.descendant(
    of: find.byType(TabBar),
    matching: find.text('الإعدادات'),
  ));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  await tapGroupSettingsRow(tester, 'مغادرة المجموعة');
  final Finder confirm = find.text('خروج');
  if (confirm.evaluate().isNotEmpty) {
    await tester.tap(confirm);
    await tester.pumpAndSettle();
  }
}

/// بيفتح منيو صفّي أنا ويدوس «إلغاء كمشرف».
Future<void> _demoteSelf(WidgetTester tester) async {
  await tester.tap(find.descendant(
    of: find.byType(TabBar),
    matching: find.text('الأعضاء'),
  ));
  await tester.pumpAndSettle();
  final Finder myRow = find.ancestor(
    of: find.text('عبدالله'),
    matching: find.byType(GroupMemberRow),
  );
  expect(myRow, findsWidgets, reason: 'صفّي لازم يكون في تاب الأعضاء');
  await tester.tap(find.descendant(
    of: myRow.first,
    matching: find.byTooltip('خيارات العضو'),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('إلغاء كمشرف'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('المشرف الوحيد: الخروج محجوب والرسالة بتظهر ومفيش نداء للسيرفر',
      (tester) async {
    final repo = await _open(tester, <ChatMemberInfo>[_me, _omar]);

    await _tryLeave(tester);

    expect(find.text(soleAdminMessage), findsOneWidget,
        reason: 'المستخدم لازم يشوف السبب قبل أي نداء');
    expect(repo.calls.where((c) => c.startsWith('leaveChat')), isEmpty,
        reason: 'الحارس قبل السيرفر: مفيش نداء خروج أصلًا');
  });

  testWidgets('مشرف مش وحيد (فيه مشرف تاني): الخروج مسموح', (tester) async {
    final repo = await _open(tester, <ChatMemberInfo>[_me, _halaAdmin, _omar]);

    await _tryLeave(tester);

    expect(repo.calls.where((c) => c.startsWith('leaveChat')), isNotEmpty,
        reason: 'فيه مشرف تاني بيفضل، فمفيش سبب للمنع');
    expect(find.text(soleAdminMessage), findsNothing);
  });

  testWidgets('مشرف مع مالك ومفيش مشرف تاني: الخروج مسموح', (tester) async {
    final repo = await _open(tester, <ChatMemberInfo>[_saraOwner, _me, _omar]);

    await _tryLeave(tester);

    expect(repo.calls.where((c) => c.startsWith('leaveChat')), isNotEmpty,
        reason: 'المالك قادر يدير المجموعة، فخروجي ما بيسيبهاش يتيمة');
    expect(find.text(soleAdminMessage), findsNothing);
  });

  testWidgets('المشرف الوحيد: «إلغاء كمشرف» محجوب بصفر نداء سيرفر',
      (tester) async {
    final repo = await _open(tester, <ChatMemberInfo>[_me, _omar]);

    await _demoteSelf(tester);

    expect(find.text(soleAdminMessage), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('setMemberRole')), isEmpty,
        reason: 'الحارس قبل السيرفر: الدور مايتغيّرش والمجموعة ما تفضلش بلا مشرف');
  });

  testWidgets('مشرف مش وحيد: بينزّل نفسه بنجاح', (tester) async {
    final repo = await _open(
        tester, <ChatMemberInfo>[_me, _halaAdmin, _omar]);

    await _demoteSelf(tester);

    expect(repo.calls, contains('setMemberRole:me:member'),
        reason: 'فيه مشرف تاني، فمفيش سبب للمنع');
    expect(find.text(soleAdminMessage), findsNothing);
  });

  testWidgets('صفّي أنا فيه «إلغاء كمشرف» بس — مفيش ترقية ولا إزالة لنفسي',
      (tester) async {
    await _open(tester, <ChatMemberInfo>[_me, _omar]);

    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('الأعضاء'),
    ));
    await tester.pumpAndSettle();

    final Finder myRow = find.ancestor(
      of: find.text('عبدالله'),
      matching: find.byType(GroupMemberRow),
    );
    await tester.tap(find.descendant(
      of: myRow.first,
      matching: find.byTooltip('خيارات العضو'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('إلغاء كمشرف'), findsOneWidget);
    expect(find.text('خليه عضو'), findsNothing);
    expect(find.text('شيله من المجموعة'), findsNothing);
  });
}
