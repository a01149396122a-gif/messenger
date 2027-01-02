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

ChatSummary _direct(String id, String uid, String name, String preview,
        {int unread = 0}) =>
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
            userId: uid,
            role: ChatRole.member,
            username: name,
            displayName: name),
      ],
      lastMessageText: preview,
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: uid,
      unreadCount: unread,
    );

ChatSummary _group() => ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: 'الفريق',
      myRole: ChatRole.owner,
      seq: 5,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'sara',
            role: ChatRole.member,
            username: 'سارة',
            displayName: 'سارة'),
      ],
      lastMessageText: 'اجتماع بكرة',
      lastMessageAt: DateTime(2026, 12, 24, 1, 0),
      lastSenderId: 'sara',
    );

Future<void> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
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
      repository: FakeRepository(me: _me, chats: <ChatSummary>[
        _direct('c1', 'sara', 'سارة', 'تمام', unread: 2),
        _direct('c2', 'mona', 'منى', 'ابعتلي الملف'),
        _group(),
      ]),
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shot: الشرائح', (WidgetTester tester) async {
    await _pump(tester);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/filters_all_412.png'));
    // الشريحة بقت بتعرض العدد جوه نفس النص («غير مقروءة ٢»)،
    // فـfind.text بالاسم لوحده مابيلاقيهاش.
    await tester.tap(find.textContaining('غير مقروءة'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/filters_unread_412.png'));
  });
}
