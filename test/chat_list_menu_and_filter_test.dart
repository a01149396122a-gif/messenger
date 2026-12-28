// عطل ٢٥٣:
// ١) «الرسائل المميزة بنجمة» في قائمة ⋮ كان بيحوّل القايمة لفلتر «المفضلة» (محادثات
//    مفضّلة) بدل ما يفتح شاشة الرسايل المميزة.
// ٢) الرجوع لتبويب «الدردشات» كان بيسيب آخر فلتر، فلو كان «المفضلة» وهي
//    فاضية المستخدم يلاقي قايمة فاضية بدل محادثاته.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatSummary row(int i) => ChatSummary(
      id: 'c$i',
      type: ChatType.group,
      title: 'فريق $i',
      myRole: ChatRole.owner,
      seq: i,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
      lastMessageText: 'آخر رسالة $i',
      lastMessageAt: DateTime(2026, 12, 20, 4, 29),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<FakeRepository> pumpList(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(
      chats: <ChatSummary>[for (var i = 1; i <= 3; i++) row(i)],
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();
    return repo;
  }

  /// تنضيف مؤقت إذن الإشعارات (٩٠ ثانية) اللي الشاشة بتسأله في أول فتح.
  Future<void> drainTimers(WidgetTester tester) =>
      tester.pump(const Duration(minutes: 2));

  testWidgets('«الرسائل المميزة بنجمة» بتفتح شاشة الرسايل المميزة', (WidgetTester t) async {
    await pumpList(t);

    await t.tap(find.byTooltip('خيارات'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(PopupMenuItem<String>, 'الرسائل المميزة بنجمة'));
    await t.pumpAndSettle();

    expect(find.byType(StarredScreen), findsOneWidget,
        reason: 'البند لازم يفتح شاشة الرسايل المميزة');
    expect(t.takeException(), isNull);

    await drainTimers(t);
  });

  testWidgets('الرجوع لتبويب الدردشات ما بيسيبش فلتر فاضي',
      (WidgetTester t) async {
    await pumpList(t);

    // فلتر «المفضلة» ومفيش ولا محادثة مفضّلة: القايمة تبقى فاضية.
    await t.tap(find.textContaining('المفضلة').first);
    await t.pumpAndSettle();
    expect(find.text('فريق 1'), findsNothing,
        reason: 'المفضلة فاضية — مفيش محادثات');

    // روح تبويب تاني وارجع.
    await t.tap(find.text('التحديثات'));
    await t.pumpAndSettle();
    await t.tap(find.text('الدردشات'));
    await t.pumpAndSettle();

    expect(find.text('فريق 1'), findsOneWidget,
        reason: 'الرجوع للدردشات لازم يعرض القايمة مش فلتر فاضي');

    await drainTimers(t);
  });
}
