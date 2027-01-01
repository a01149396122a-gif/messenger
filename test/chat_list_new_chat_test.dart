// جروب جديد بيتعمل وأنا عضو فيه من غير أي رسالة: صفه لازم يظهر في القايمة
// من غير ريلود.
//
// العيب (بناء ٣٢٧): قناة `user:<uid>` كانت بتبعت `message_changed` بس،
// واللي بيتبعت من تريجر الرسائل. جروب جديد مفيهوش رسالة = مفيش أي إشارة،
// فالقايمة بتفضل ناقصة الصف لحد ريلود كامل (بلاغ: ٤٠ ثانية+ ومرة تانية
// لحد ١٣٠ ثانية).
//
// flutter test test/chat_list_new_chat_test.dart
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
      seq: 1,
      lastMessageText: '',
      lastMessageAt: DateTime(2026, 12, 27, 19),
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.member,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('حدث «محادثة جديدة» بيضيف الصف من غير ريلود',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(chats: <ChatSummary>[row('c1', 'خالد')]);
    // الجروب الجديد مش في القايمة الابتدائية، بس `loadChat` بيرجّعه —
    // زي السيرفر بالظبط.
    repo.extraChats['c2'] = row('c2', 'جروب الشغل');

    final chatChanges = StreamController<Map<String, dynamic>>.broadcast();
    addTearDown(chatChanges.close);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        chatListChanges: chatChanges.stream,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('جروب الشغل'), findsNothing,
        reason: 'الجروب ظاهر قبل ما يوصل أي حدث');

    // الإشارة اللي التريجر بيبعتها لما أتضاف عضو.
    chatChanges.add(<String, dynamic>{'chat_id': 'c2', 'event': 'chat_changed'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('جروب الشغل'), findsOneWidget,
        reason: 'الجروب الجديد ماظهرش في القايمة بعد الحدث');
    expect(repo.calls.where((String c) => c == 'loadChat:c2'), isNotEmpty,
        reason: 'القايمة ماسألتش السيرفر عن المحادثة الجديدة');

    await tester.pump(const Duration(minutes: 2));
  });
}
