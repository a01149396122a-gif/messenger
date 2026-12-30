// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';

/// «من يقدر يبعت» في تاب إعدادات المجموعة (patch_137).
///
/// القاعدة: الصف بيرسم بس لو السيرفر عنده العمود (`send_permission` مش
/// null) **و** أنا مشرف. لو الترحيل ما اتطبّقش، الصف مايظهرش خالص — مفيش
/// إعداد بيفتح على الفاضي ولا قيمة وهمية.

const AppUser _meUser = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _group({
  ChatRole role = ChatRole.admin,
  String? sendPermission = ChatSendPermission.all,
}) =>
    ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: role,
      seq: 12,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
            userId: 'owner',
            role: ChatRole.owner,
            username: 'sara',
            displayName: 'سارة'),
        ChatMemberInfo(
            userId: 'me',
            role: role,
            username: 'abdullah',
            displayName: 'عبدالله'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
      sendPermission: sendPermission,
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

const ValueKey<String> _rowKey = ValueKey<String>('group_send_permission_row');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<FakeRepository> open(WidgetTester tester, ChatSummary chat) async {
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: chat,
      me: _meUser,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('الإعدادات'),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    return repo;
  }

  testWidgets('الصف بيظهر للمشرف بقيمة «كل المشاركين»', (tester) async {
    await open(tester, _group());

    expect(find.byKey(_rowKey), findsOneWidget);
    expect(find.text('من يقدر يبعت'), findsOneWidget);
    expect(find.text('كل المشاركين'), findsOneWidget);
  });

  testWidgets('مجموعة «المشرفين بس» بتتعرض في الصف', (tester) async {
    await open(tester, _group(sendPermission: ChatSendPermission.admins));

    expect(find.byKey(_rowKey), findsOneWidget);
    expect(find.text('المشرفين فقط'), findsOneWidget);
  });

  testWidgets('السيرفر القديم (مفيش عمود): الصف مش موجود', (tester) async {
    await open(tester, _group(sendPermission: null));

    expect(find.byKey(_rowKey), findsNothing);
    expect(find.text('من يقدر يبعت'), findsNothing);
    // وباقي الإعدادات زي ما هي — الصف مش واخد مكانه في الشاشة.
    expect(find.text('إشعارات المجموعة'), findsOneWidget);
  });

  testWidgets('عضو عادي: الصف مش موجود', (tester) async {
    await open(tester, _group(role: ChatRole.member));

    expect(find.byKey(_rowKey), findsNothing);
  });

  testWidgets('الاختيار بيحفظ على السيرفر والقيمة بتتغير في الصف',
      (tester) async {
    final repo = await open(tester, _group());

    await tester.tap(find.text('من يقدر يبعت'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(
        const ValueKey<String>('send_permission_admins')));
    await tester.pumpAndSettle();

    expect(
        repo.calls.where((c) => c == 'setChatSendPermission:group-1:admins'),
        isNotEmpty);
    expect(find.text('المشرفين فقط'), findsOneWidget);
  });

  testWidgets('فشل الحفظ: الصف بيفضل على القيمة القديمة وبيظهر سبب', (tester) async {
    final repo = await open(tester, _group());
    repo.sendPermissionFailure = () => PostgrestException(
          message: 'admins only',
          code: '42501',
        );

    await tester.tap(find.text('من يقدر يبعت'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(
        const ValueKey<String>('send_permission_admins')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('المشرفين بس اللي يقدروا يعملوا ده.'), findsOneWidget);
    // الصف نفسه لسه على القيمة القديمة (الشيت اللي اتقفل كان بيعرض
    // الاختيارين، فبنقيس على الصف مش على الشاشة كلها).
    expect(
        find.descendant(of: find.byKey(_rowKey), matching: find.text('كل المشاركين')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(_rowKey), matching: find.text('المشرفين فقط')),
        findsNothing);
  });

  testWidgets('نفس الاختيار = مفيش نداء للسيرفر', (tester) async {
    final repo = await open(tester, _group());

    await tester.tap(find.text('من يقدر يبعت'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('send_permission_all')));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('setChatSendPermission')),
        isEmpty);
  });
}
