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

const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _chat(
  String id,
  String name, {
  int disappearing = 0,
  int unread = 0,
}) =>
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
            userId: 'u-$id',
            role: ChatRole.member,
            username: name,
            displayName: name),
      ],
      lastMessageText: 'تمام، نتقابل الساعة ٧',
      lastMessageAt: DateTime(2026, 12, 19, 4, 46),
      lastSenderId: 'u-$id',
      unreadCount: unread,
      disappearingSeconds: disappearing,
    );

void main() {
  testWidgets('shot: المؤقّت في الصف', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(me: _me, chats: <ChatSummary>[
      _chat('c1', 'سارة', disappearing: 604800, unread: 12),
      _chat('c2', 'منى', disappearing: 86400),
      _chat('c3', 'خالد'),
    ]);
    repo.chatFlags['c1'] = ChatFlags(
      mutedUntil: DateTime.now().add(const Duration(days: 3)),
      pinnedAt: DateTime.now(),
    );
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
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/list_timer.png'));
  });
}
