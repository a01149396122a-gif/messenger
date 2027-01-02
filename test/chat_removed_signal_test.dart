// إشارة «اتشلت من المجموعة»: العضو اللي اتشال لازم الصف يختفي من قايمته
// فورًا، مش بعد login جديد.
//
// الخادم: `tg_member_removed` بيبعت `chat_removed` على `user:<uid>`
// (supabase/patch_187_member_removed_signal.sql). هنا بنتأكد إن العميل
// بيشيل الصف لما الإشارة توصل.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatSummary row(String id, String title) => ChatSummary(
      id: id,
      type: ChatType.group,
      title: title,
      myRole: ChatRole.member,
      seq: 3,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.member,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'owner',
            role: ChatRole.owner,
            username: 'owner',
            displayName: 'سامح'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 30, 10, 0),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('إشارة chat_removed بتشيل الصف من القايمة', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final List<ChatSummary> serverChats = <ChatSummary>[
      row('c1', 'فريق الشغل'),
      row('c2', 'الإمتحانات'),
    ];
    final repo = FakeRepository(chats: serverChats);
    final signals = StreamController<Map<String, dynamic>>.broadcast();
    addTearDown(signals.close);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        chatListChanges: signals.stream,
      ),
    ));
    await tester.pump();
    expect(find.text('الإمتحانات'), findsOneWidget);

    // السيرفر بقى مش بيرجّع الصف (مش عضو)، والإشارة وصلت.
    serverChats.removeWhere((ChatSummary c) => c.id == 'c2');
    signals.add(<String, dynamic>{'chat_id': 'c2', 'event': 'chat_removed'});
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('الإمتحانات'), findsNothing,
        reason: 'الصف فضل في القايمة بعد إشارة الإزالة');
    expect(find.text('فريق الشغل'), findsOneWidget);
    expect(repo.calls, contains('loadChat:c2'));
  });
}
