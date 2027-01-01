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

ChatSummary _direct(
  String id,
  String uid,
  String name, {
  int unread = 0,
  DateTime? at,
  String preview = 'تمام، نتقابل الساعة ٧',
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
      // تاريخ ثابت: اللقطة لازم تبقى ثابتة، والتوقيت الحقيقي بيتغير كل
      // دقيقة. صيغة «النهارده» متغطية في qa_list_chips_ref_test.
      lastMessageAt: at ?? DateTime(2026, 12, 19, 4, 46),
      lastSenderId: uid,
      unreadCount: unread,
    );

ChatSummary _group(String id, String title) => ChatSummary(
      id: id,
      type: ChatType.group,
      title: title,
      myRole: ChatRole.owner,
      seq: 9,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        const ChatMemberInfo(
            userId: 'sara',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
      lastMessageText: 'اجتماع بكرة الصبح',
      lastMessageAt: DateTime(2026, 12, 10, 6, 30),
      lastSenderId: 'sara',
    );

void main() {
  testWidgets('shot: القايمة بمرجع ٣٤١٥٣٧', (WidgetTester tester) async {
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
          _direct('c1', 'sara', 'سارة', unread: 3),
          _direct('c2', 'mona', 'منى', unread: 120, preview: 'ابعتلي الملف'),
          _group('g1', 'فريق الشغل'),
        ]),
        auth: AuthService(),
        me: _me,
        statusRepository: FakeStatusRepository(),
      ),
    ));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/list_chips_ref.png'));
  });
}
