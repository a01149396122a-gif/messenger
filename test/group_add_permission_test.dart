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

/// «من يقدر يضيف أعضاء» في تاب إعدادات المجموعة (patch_143).
///
/// نفس قاعدة «من يقدر يبعت»: الصف بيرسم بس لو العمود على السيرفر
/// (`add_permission` مش null) **و** أنا مشرف.

const AppUser _meUser = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _group({
  ChatRole role = ChatRole.admin,
  String? addPermission = ChatSendPermission.admins,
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
      addPermission: addPermission,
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

const ValueKey<String> _rowKey = ValueKey<String>('group_add_permission_row');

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

  testWidgets('الصف بيظهر للمشرف بقيمة «المشرفين فقط» (الافتراضي)', (tester) async {
    await open(tester, _group());

    expect(find.byKey(_rowKey), findsOneWidget);
    expect(find.text('من يقدر يضيف أعضاء'), findsOneWidget);
    expect(
        find.descendant(of: find.byKey(_rowKey), matching: find.text('المشرفين فقط')),
        findsOneWidget);
  });

  testWidgets('«كل المشاركين» بتتعرض في الصف', (tester) async {
    await open(tester, _group(addPermission: ChatSendPermission.all));

    expect(
        find.descendant(of: find.byKey(_rowKey), matching: find.text('كل المشاركين')),
        findsOneWidget);
  });

  testWidgets('السيرفر القديم (مفيش عمود): الصف مش موجود', (tester) async {
    await open(tester, _group(addPermission: null));

    expect(find.byKey(_rowKey), findsNothing);
    expect(find.text('من يقدر يضيف أعضاء'), findsNothing);
  });

  testWidgets('عضو عادي: الصف مش موجود', (tester) async {
    await open(tester, _group(role: ChatRole.member));
    expect(find.byKey(_rowKey), findsNothing);
  });

  testWidgets('الاختيار بيحفظ على السيرفر والقيمة بتتغير', (tester) async {
    final repo = await open(tester, _group());

    await tester.tap(find.text('من يقدر يضيف أعضاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('add_permission_all')));
    await tester.pumpAndSettle();

    expect(
        repo.calls.where((c) => c == 'setChatAddPermission:group-1:all'),
        isNotEmpty);
    expect(
        find.descendant(of: find.byKey(_rowKey), matching: find.text('كل المشاركين')),
        findsOneWidget);
  });

  testWidgets('فشل الحفظ: الصف بيفضل على القيمة القديمة وبيظهر سبب', (tester) async {
    final repo = await open(tester, _group());
    repo.addPermissionFailure = () => PostgrestException(
          message: 'admins only',
          code: '42501',
        );

    await tester.tap(find.text('من يقدر يضيف أعضاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('add_permission_all')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('المشرفين بس اللي يقدروا يعملوا ده.'), findsOneWidget);
    expect(
        find.descendant(of: find.byKey(_rowKey), matching: find.text('المشرفين فقط')),
        findsOneWidget);
  });

  testWidgets('نفس الاختيار = مفيش نداء للسيرفر', (tester) async {
    final repo = await open(tester, _group());

    await tester.tap(find.text('من يقدر يضيف أعضاء'));
    await tester.pumpAndSettle();
    await tester.tap(
        find.byKey(const ValueKey<String>('add_permission_admins')));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('setChatAddPermission')),
        isEmpty);
  });
}
