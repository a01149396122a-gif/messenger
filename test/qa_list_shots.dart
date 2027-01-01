import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/camera_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _direct({
  required String id,
  required String uid,
  required String name,
  required String preview,
  int unread = 0,
  int minutes = 5,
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
            userId: uid,
            role: ChatRole.member,
            username: name,
            displayName: name),
      ],
      lastMessageText: preview,
      lastMessageAt:
          DateTime(2026, 12, 24, 2, 0).subtract(Duration(minutes: minutes)),
      lastSenderId: uid,
      unreadCount: unread,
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
        _direct(
            id: 'c1',
            uid: 'sara',
            name: 'سارة',
            preview: 'تمام، نتقابل الساعة ٧',
            unread: 2),
        _direct(id: 'c2', uid: 'mona', name: 'منى', preview: 'ابعتلي الملف'),
        _direct(id: 'c3', uid: 'khaled', name: 'خالد', preview: 'أبشر'),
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
  testWidgets('shot: القايمة', (WidgetTester tester) async {
    await _pump(tester);
    await _shot(tester, 'list');
  });

  testWidgets('shot: قائمة ⋮', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await _shot(tester, 'list_menu');
  });

  testWidgets('shot: الكاميرا', (WidgetTester tester) async {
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
      home: CameraScreen(
        repository: FakeRepository(me: _me, chats: <ChatSummary>[
          _direct(id: 'c1', uid: 'sara', name: 'سارة', preview: 'تمام'),
          _direct(id: 'c2', uid: 'mona', name: 'منى', preview: 'ابعتلي'),
        ]),
        me: _me,
        capture: () async => null,
      ),
    ));
    await tester.pumpAndSettle();
    await _shot(tester, 'camera');
  });

  testWidgets('shot: البحث', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('ابحث').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ساره');
    await tester.pumpAndSettle();
    await _shot(tester, 'list_search');
  });
}
