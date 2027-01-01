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

Future<void> _pump(WidgetTester tester, double width) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = Size(width, 915);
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
        _direct('c1', 'sara', 'سارة', 'تمام، نتقابل الساعة ٧', unread: 2),
        _direct('c2', 'mona', 'منى', 'ابعتلي الملف'),
        _direct('c3', 'khaled', 'خالد', 'أبشر'),
        _direct('c4', 'tarek', 'طارق', 'ماشي'),
        _direct('c5', 'hoda', 'هدى', 'بكرة الصبح', unread: 150),
      ]),
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _shot(WidgetTester tester, String name) => expectLater(
    find.byType(MaterialApp), matchesGoldenFile('shots/qa/$name.png'));

void main() {
  testWidgets('shot: 412 الدردشات', (WidgetTester tester) async {
    await _pump(tester, 412);
    await _shot(tester, 'nav_chats_412');
  });

  testWidgets('shot: 412 التحديثات', (WidgetTester tester) async {
    await _pump(tester, 412);
    await tester.tap(find.text('التحديثات'));
    await tester.pumpAndSettle();
    await _shot(tester, 'nav_updates_412');
  });

  testWidgets('shot: 412 المكالمات', (WidgetTester tester) async {
    await _pump(tester, 412);
    await tester.tap(find.text('المكالمات'));
    await tester.pumpAndSettle();
    await _shot(tester, 'nav_calls_412');
  });

  testWidgets('shot: 360 الدردشات', (WidgetTester tester) async {
    await _pump(tester, 360);
    await _shot(tester, 'nav_chats_360');
  });
}
