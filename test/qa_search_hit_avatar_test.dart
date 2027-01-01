// أفاتار نتايج البحث في قايمة المحادثات: ٤٨dp زي صفوف القايمة (APK)،
// والتعليق القديم اللي كان بيقول ٥٢ ما يرجعش.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _chat(String id, String name) => ChatSummary(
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
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 19, 4, 46),
      lastSenderId: 'u-$id',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('S1 أفاتار نتيجة البحث ٤٨ زي صف القايمة',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ChatSummary chat = _chat('c1', 'سارة');
    final FakeRepository repo = FakeRepository(
      me: _me,
      chats: <ChatSummary>[chat],
      messages: <String, List<ChatMessage>>{
        chat.id: <ChatMessage>[
          ChatMessage(
            id: 'm1',
            chatId: chat.id,
            seq: 3,
            senderId: 'u-c1',
            content: 'تمام يا هندسة',
            type: 'text',
            createdAt: DateTime(2026, 12, 19, 4, 40),
          ),
        ],
      },
    );

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: _me,
        statusRepository: FakeStatusRepository(),
      ),
    ));
    await tester.pumpAndSettle();

    // وضع البحث: الشريط اللي تحت الهيدر بيفتحه.
    await tester.tap(find.byKey(const Key('chat_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'تمام');
    // ديماونس البحث ٤٠٠ مللي.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    final Finder hitAvatar = find.descendant(
      of: find.byType(ListTile).first,
      matching: find.byType(UserAvatar),
    );
    expect(hitAvatar, findsOneWidget, reason: 'صف النتيجة فيه أفاتار');
    expect(tester.getSize(hitAvatar), const Size(Sizes.listAvatar, Sizes.listAvatar),
        reason: '٤٨dp زي صف القايمة، مش ٥٢');
    expect(tester.widget<UserAvatar>(hitAvatar).radius, Sizes.listAvatar / 2);
  });

  test('S2 التعليق القديم (٥٢) اتشال من كود نتايج البحث', () {
    final String src =
        File('lib/features/chats/chat_list_screen.dart').readAsStringSync();
    expect(src.contains('نفس مقاس أفاتار صفوف القايمة (52)'), isFalse,
        reason: 'التعليق كان بيقول ٥٢ والكود بيعمل ٥٢ والقايمة ٤٨');
    expect(src.contains('RsAvatarSize.list'), isTrue);
  });
}
