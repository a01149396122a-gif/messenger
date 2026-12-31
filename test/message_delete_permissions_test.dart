import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'message_menu_test_utils.dart';

/// مين يقدر يحذف رسالة مين.
///
/// في الجروب الأدمن بيشيل رسالة أي حد، والعضو العادي بيشيل رسالته بس.
/// ده كان مكشوف: الاختبارات كانت بتغطي الحذف الناعم (soft_delete_commit)
/// لكن مفيش اختبار بيسأل «هل الزرار ده المفروض يظهر أصلًا؟».
ChatSummary group({required ChatRole myRole}) => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'الشلة',
      myRole: myRole,
      seq: 2,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me', role: ChatRole.owner, username: 'abdullah', displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend', role: ChatRole.member, username: 'sara', displayName: 'سارة'),
      ],
      lastMessageText: 'كلام سارة',
      lastMessageAt: DateTime(2026, 12, 20, 10, 30),
    );

FakeRepository repoWithFriendsMessage() => FakeRepository(
      chats: <ChatSummary>[group(myRole: ChatRole.owner)],
      messages: <String, List<ChatMessage>>{
        'group-1': <ChatMessage>[
          message(
            id: 'm-friend',
            chatId: 'group-1',
            seq: 1,
            senderId: 'friend',
            content: 'كلام سارة',
          createdAt: DateTime.now().subtract(const Duration(minutes: 1)),
          ),
        ],
      },
    );

Future<void> openMenu(WidgetTester tester) async {
  await tester.longPress(find.textContaining('كلام سارة'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('الأدمن في الجروب بيشيل رسالة عضو تاني', (tester) async {
    final repo = repoWithFriendsMessage();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: group(myRole: ChatRole.owner)),
    ));
    await tester.pumpAndSettle();

    await openMenu(tester);
    await tapMessageMenuLabel(tester, 'حذف للجميع');
    await confirmDeleteDialog(tester, choose: 'حذف للجميع');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // السلوك الحالي (مقصود ومكتوب في `_deleteForEveryone`): **مفيش مهلة
    // تراجع**. الحذف للجميع بيتنفّذ فورًا زي واتساب، والصف بيفضل ظاهر لحد
    // ما السيرفر يرد — لأن الشيل المبكر كان بيكدب لو الطلب ما وصلش.
    // التست القديم كان بيطالب بـ«تراجع» ٦ ثواني وتأجيل النداء.
    expect(repo.calls, contains('deleteMessage:m-friend'),
        reason: 'النداء بيتبعت فورًا، مش بعد مهلة');
    expect(find.text('تراجع'), findsNothing,
        reason: 'مفيش وعد تراجع في الذاكرة بس');
  });

  testWidgets('العضو العادي مش شايف «حذف» على رسالة حد تاني', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[group(myRole: ChatRole.member)],
      messages: <String, List<ChatMessage>>{
        'group-1': <ChatMessage>[
          message(
            id: 'm-friend',
            chatId: 'group-1',
            seq: 1,
            senderId: 'friend',
            content: 'كلام سارة',
          createdAt: DateTime.now().subtract(const Duration(minutes: 1)),
          ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: group(myRole: ChatRole.member)),
    ));
    await tester.pumpAndSettle();

    await openMenu(tester);

    expect(messageMenuLabel('حذف للجميع'), findsNothing,
        reason: 'عضو عادي مينفعش يحذف كلام غيره');
    expect(messageMenuLabel('انسخ النص'), findsWidgets,
        reason: 'القائمة نفسها لازم تكون فتحت');
  });

  testWidgets('العضو العادي بيشيل رسالته هو', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[group(myRole: ChatRole.member)],
      messages: <String, List<ChatMessage>>{
        'group-1': <ChatMessage>[
          message(
            id: 'm-mine',
            chatId: 'group-1',
            seq: 1,
            senderId: 'me',
            content: 'كلامي أنا',
          createdAt: DateTime.now().subtract(const Duration(minutes: 1)),
          ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: group(myRole: ChatRole.member)),
    ));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('كلامي أنا'));
    await tester.pumpAndSettle();
    await tapMessageMenuLabel(tester, 'حذف للجميع');
    await confirmDeleteDialog(tester, choose: 'حذف للجميع');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 7));
    await tester.pump();

    expect(repo.calls, contains('deleteMessage:m-mine'));
  });
}
