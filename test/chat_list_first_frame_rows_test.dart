// عطل ٢٥٣: قايمة المحادثات كانت بتخسر ٨٨px من ارتفاعها (بادنج الزر العائم
// كان بره القايمة)، فخمس محادثات كانت بتطلع صفين وصف تالت مقطوع والباقي
// مش بيترسم لحد ما تعمل سكرول — مع إن فيه مساحة فاضية تحت آخر صف مرسوم.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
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

  Future<void> pumpList(WidgetTester tester, Size size) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(
      chats: <ChatSummary>[for (var i = 1; i <= 5; i++) row(i)],
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    // فريم واحد بالظبط: من غير سكرول ومن غير انتظار حركات.
    await tester.pump();
  }

  for (final Size size in const <Size>[Size(412, 915), Size(390, 844)]) {
    testWidgets(
        '٥ محادثات كلهم مرسومين من أول فريم — ${size.width.toInt()}×${size.height.toInt()}',
        (WidgetTester tester) async {
      await pumpList(tester, size);

      for (var i = 1; i <= 5; i++) {
        expect(find.text('فريق $i'), findsOneWidget,
            reason: 'الصف $i لازم يكون مرسوم من غير سكرول');
      }

      await tester.pump(const Duration(minutes: 2));
    });
  }

  testWidgets('القايمة بتملا المساحة لحد شريط التنقل — مفيش فراغ ٨٨px',
      (WidgetTester tester) async {
    const Size size = Size(390, 844);
    await pumpList(tester, size);

    final Rect list = tester.getRect(find.byType(ListView).first);
    final Rect nav = tester.getRect(find.byType(NavigationBar));
    expect(list.bottom, moreOrLessEquals(nav.top, epsilon: 1),
        reason: 'مفيش بادنج سفلي بره القايمة بياكل من ارتفاعها');

    await tester.pump(const Duration(minutes: 2));
  });
}
