import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// حالات قايمة المحادثات اللي المراجعة اتكلمت عنها:
/// - مفيش شارة على محادثة آخر رسالة فيها من صاحب الحساب.
/// - مفيش شريط خطأ فوق القايمة.
/// - مفيش طفح (overflow) على 360 و412، فاتح وغامق.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget app(Widget home, {required Brightness brightness}) => MaterialApp(
        theme: brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light(),
        home: Directionality(textDirection: TextDirection.rtl, child: home),
      );

  Future<void> settle(WidgetTester tester) async {
    await tester.pumpAndSettle();
    // حوار إذن الإشعارات بيظهر في الاختبار (مفيش بلجن) وبياكل اللمس.
    final later = find.text('مش دلوقتي');
    if (later.evaluate().isNotEmpty) {
      await tester.tap(later);
      await tester.pumpAndSettle();
    }
  }

  ChatSummary chat({
    required String id,
    required String senderId,
    required String text,
    int unread = 0,
  }) =>
      ChatSummary(
        id: id,
        type: ChatType.direct,
        title: '',
        myRole: ChatRole.owner,
        seq: 10,
        members: const <ChatMemberInfo>[
          ChatMemberInfo(
              userId: 'me', role: ChatRole.owner, username: 'a', displayName: 'عبدالله'),
          ChatMemberInfo(
              userId: 'friend', role: ChatRole.member, username: 's', displayName: 'سارة'),
        ],
        lastMessageText: text,
        lastMessageAt: DateTime.now(),
        lastSenderId: senderId,
        unreadCount: unread,
      );

  testWidgets('شارة غير مقروء مش بتظهر لما آخر رسالة مني', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[
      chat(id: 'c1', senderId: 'me', text: 'آخر كلامي أنا', unread: 2),
    ]);
    await tester.pumpWidget(app(
      ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
      ),
      brightness: Brightness.light,
    ));
    await settle(tester);

    // العدّاد في الداتا لسه ٢، لكن مفيش حاجة غير مقروءة: آخر رسالة مني.
    expect(find.text('٢'), findsNothing);
    expect(find.text('2'), findsNothing);
  });

  testWidgets('شارة غير مقروء بتظهر لما آخر رسالة من الطرف التاني',
      (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[
      chat(id: 'c1', senderId: 'friend', text: 'رسالة جديدة', unread: 2),
    ]);
    await tester.pumpWidget(app(
      ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
      ),
      brightness: Brightness.light,
    ));
    await settle(tester);
    expect(find.text('٢'), findsOneWidget);
  });

  for (final width in <double>[360, 412]) {
    for (final brightness in Brightness.values) {
      testWidgets('مفيش طفح ولا شريط خطأ على $width ${brightness.name}',
          (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final repo = FakeRepository(chats: <ChatSummary>[
          chat(id: 'c1', senderId: 'friend', text: 'رسالة جديدة', unread: 3),
          chat(id: 'c2', senderId: 'me', text: 'آخر كلامي أنا'),
        ]);
        await tester.pumpWidget(app(
          ChatListScreen(
            repository: repo,
            auth: AuthService(),
            me: repo.me,
          ),
          brightness: brightness,
        ));
        await settle(tester);

        expect(tester.takeException(), isNull);
        expect(find.text('تعذّر تحميل الحالات'), findsNothing);
        expect(find.text('جرّب تاني'), findsNothing);
      });
    }
  }
}
