// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/data/incoming_intent.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/web_link_parse.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/group_invite_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';

/// رابط دعوة المجموعة (patch_142): بند القائمة، الشيت (إنشاء/نسخ/إلغاء)،
/// والانضمام من لينك. القاعدة: لو الدوال مش على السيرفر، مفيش بند خالص.

const AppUser _meUser = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _group({ChatRole role = ChatRole.admin}) => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: role,
      seq: 12,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
            userId: 'owner',
            role: ChatRole.owner,
            username: 'sara',
            displayName: 'سارة'),
        ChatMemberInfo(
            userId: 'me',
            role: role,
            username: 'abdullah',
            displayName: 'عبدالله'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
      sendPermission: ChatSendPermission.all,
    );

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('تحليل اللينك', () {
    test('كود الدعوة من أشكال الروابط', () {
      expect(inviteCodeFromWebUrl('https://x.dev/messenger-web/#/join/abc123'),
          'abc123');
      expect(inviteCodeFromWebUrl('https://x.dev/messenger-web/?join=abc123'),
          'abc123');
      expect(inviteCodeFromWebUrl('https://x.dev/messenger-web/#/chat/c1'), isNull);
      expect(inviteCodeFromWebUrl('https://x.dev/messenger-web/'), isNull);
    });

    test('رابط الدعوة اللي بيتنسخ', () {
      expect(inviteLinkFor('https://x.dev/m/', 'abc', web: false),
          'messenger://join/abc');
      expect(inviteLinkFor('https://x.dev/m', 'abc', web: true),
          'https://x.dev/m/?join=abc');
    });

    test('رابط الدعوة على الويب مفيهوش # والكود في الـquery', () {
      final String link = webInviteLink('https://h.github.io/messenger-web/#/', 'abc');
      expect(link, 'https://h.github.io/messenger-web/?join=abc');
      expect(link.contains('#'), isFalse);
      expect(Uri.parse(link).queryParameters['join'], 'abc');
    });

    test('اللينك الجاي من أندرويد', () {
      final IncomingIntent intent = IncomingIntent.fromMap(<String, dynamic>{
        'kind': IncomingIntent.linkKind,
        'url': 'messenger://join/abc123',
      })!;
      expect(intent.inviteCode, 'abc123');
      expect(intent.chatId, isNull);

      final IncomingIntent web = IncomingIntent.fromMap(<String, dynamic>{
        'kind': IncomingIntent.linkKind,
        'url': 'https://x.dev/messenger-web/#/join/zzz',
      })!;
      expect(web.inviteCode, 'zzz');
    });
  });

  group('بند «رابط الدعوة»', () {
    Future<FakeRepository> open(WidgetTester tester, ChatSummary chat,
        {bool available = true}) async {
      final repo = FakeRepository(chats: <ChatSummary>[chat]);
      repo.chatInviteAvailable = available;
      await tester.pumpWidget(_app(GroupInfoScreen(
        repository: repo,
        chat: chat,
        me: _meUser,
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group-info-more')));
      await tester.pumpAndSettle();
      return repo;
    }

    testWidgets('بيظهر للمشرف لما الميزة موجودة', (tester) async {
      await open(tester, _group());
      expect(find.text('رابط الدعوة'), findsOneWidget);
    });

    testWidgets('بيختفي لما الترحيل ما اتطبّقش', (tester) async {
      final repo = await open(tester, _group(), available: false);
      expect(find.text('رابط الدعوة'), findsNothing);
      expect(repo.calls.where((c) => c.startsWith('chatInviteState')), isNotEmpty);
    });

    testWidgets('بيختفي للعضو العادي', (tester) async {
      final repo = await open(tester, _group(role: ChatRole.member));
      expect(find.text('رابط الدعوة'), findsNothing);
      // العضو مشرفش: مفيش نداء للسيرفر أصلًا.
      expect(repo.calls.where((c) => c.startsWith('chatInviteState')), isEmpty);
    });

    testWidgets('الشيت بيعمل رابط ويعرضه', (tester) async {
      final repo = await open(tester, _group());
      await tester.tap(find.text('رابط الدعوة'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('group_invite_create')),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('group_invite_create')));
      await tester.pumpAndSettle();

      expect(repo.calls.where((c) => c.startsWith('createChatInvite:group-1')),
          isNotEmpty);
      expect(find.byKey(const ValueKey<String>('group_invite_link')),
          findsOneWidget);
      expect(find.textContaining('join/code-group-1'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('group_invite_copy')),
          findsOneWidget);
    });

    testWidgets('إلغاء الرابط بينادي السيرفر والزرار بيرجع', (tester) async {
      final repo = FakeRepository(chats: <ChatSummary>[_group()]);
      repo.inviteCodes['group-1'] = 'abc';
      await tester.pumpWidget(_app(GroupInfoScreen(
        repository: repo,
        chat: _group(),
        me: _meUser,
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group-info-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('رابط الدعوة'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('group_invite_revoke')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الغيه'));
      await tester.pumpAndSettle();

      expect(repo.calls.where((c) => c.startsWith('revokeChatInvite:group-1')),
          isNotEmpty);
      expect(find.byKey(const ValueKey<String>('group_invite_create')),
          findsOneWidget);
    });
  });

  group('الانضمام من لينك', () {
    Widget host(FakeRepository repo, {required String code}) => _app(
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => joinGroupByInvite(
                    context,
                    repository: repo,
                    me: _meUser,
                    code: code,
                  ),
                  child: const Text('انضم'),
                ),
              ),
            ),
          ),
        );

    testWidgets('كود صح: بينضم وبيفتح المحادثة', (tester) async {
      final repo = FakeRepository(chats: <ChatSummary>[_group()]);
      repo.inviteChats['abc'] = 'group-1';
      await tester.pumpWidget(host(repo, code: 'abc'));

      await tester.tap(find.text('انضم'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('انضم').last); // زرار تأكيد الحوار
      await tester.pumpAndSettle();

      expect(repo.calls.where((c) => c == 'joinChatByInvite:abc'), isNotEmpty);
      expect(find.byType(ChatScreen), findsOneWidget);
    });

    testWidgets('كود ملغي: رسالة مفهومة ومفيش محادثة', (tester) async {
      final repo = FakeRepository(chats: <ChatSummary>[_group()]);
      await tester.pumpWidget(host(repo, code: 'dead'));

      await tester.tap(find.text('انضم'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('انضم').last);
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('الرابط مش شغّال'), findsOneWidget);
      expect(find.byType(ChatScreen), findsNothing);
    });

    testWidgets('فشل السيرفر: رسالة عامة ومفيش محادثة', (tester) async {
      final repo = FakeRepository(chats: <ChatSummary>[_group()]);
      repo.inviteFailure = () =>
          PostgrestException(message: 'too many attempts', code: 'P0001');
      await tester.pumpWidget(host(repo, code: 'abc'));

      await tester.tap(find.text('انضم'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('انضم').last);
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('جرّبت كتير'), findsOneWidget);
      expect(find.byType(ChatScreen), findsNothing);
    });
  });

  // الشيت بيفتح من القائمة، والتستات فوق بتغطيه. السطر ده بيمنع حذف
  // الدالة العامة من غير ما حد ياخد باله.
  test('showGroupInviteSheet موجودة كواجهة عامة', () {
    expect(showGroupInviteSheet, isNotNull);
    expect(ChatInviteState.unavailable.available, isFalse);
  });
}
