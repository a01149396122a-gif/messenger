// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// «إشعارات المجموعة» في تاب الإعدادات — الصف الوحيد اللي كان ناقص في
/// معلومات المجموعة وليه دالة في الريبو أصلًا (`setChatMute`).

const AppUser _meUser = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _group() => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.admin,
      seq: 12,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'owner', role: ChatRole.owner, username: 'sara', displayName: 'سارة'),
        ChatMemberInfo(
            userId: 'me', role: ChatRole.admin, username: 'abdullah', displayName: 'عبدالله'),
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

  Future<FakeRepository> open(WidgetTester tester, {ChatFlags? flags}) async {
    final chat = _group();
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    if (flags != null) repo.chatFlags['group-1'] = flags;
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

  testWidgets('الصف بيظهر «مفعّلة» والكتم بينادي السيرفر', (tester) async {
    final repo = await open(tester);

    expect(find.byKey(const ValueKey<String>('group_notifications_row')),
        findsOneWidget);
    expect(find.text('إشعارات المجموعة'), findsOneWidget);
    expect(find.text('مفعّلة'), findsOneWidget);

    await tester.tap(find.text('إشعارات المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أسبوع'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('setChatMute:group-1')),
        isNotEmpty);
    // الحالة على الشاشة اتغيّرت على طول.
    expect(find.text('مكتومة أسبوع'), findsOneWidget);
  });

  testWidgets('مكتومة: الصف بيقول كده وفيه خيار إلغاء الكتم', (tester) async {
    final repo = await open(
      tester,
      flags: ChatFlags(mutedUntil: DateTime.now().add(const Duration(days: 7))),
    );

    expect(find.text('مكتومة أسبوع'), findsOneWidget);

    await tester.tap(find.text('إشعارات المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء الكتم'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('setChatMute:group-1')),
        isNotEmpty);
    expect(find.text('مفعّلة'), findsOneWidget);
  });
}
