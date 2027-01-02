import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/design/widgets/app_menu.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// ريبو بيرجّع مستخدم مش موجود في قايمة الأعضاء، و«الإضافة» عنده بتنجح من
/// غير ما تضيف حد — زي `on conflict do nothing` في الداتابيز.
class GhostRepository extends FakeRepository {
  GhostRepository({super.chats});

  @override
  Future<AppUser?> findByUsername(String username) async {
    calls.add('findByUsername:$username');
    return const AppUser(
      id: 'ghost',
      username: 'ghost',
      displayName: 'شبح',
      onboarded: true,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  ChatSummary group({
    required ChatRole myRole,
    required List<ChatMemberInfo> members,
    String title = 'الشلة',
  }) =>
      ChatSummary(
        id: 'group-1',
        type: ChatType.group,
        title: title,
        myRole: myRole,
        seq: 2,
        members: members,
        lastMessageText: 'أهلاً',
        lastMessageAt: DateTime(2026, 12, 22, 10, 30),
      );

  Future<void> open(WidgetTester tester, FakeRepository repo, ChatSummary chat) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: GroupInfoScreen(repository: repo, chat: chat, me: repo.me),
    ));
    await tester.pumpAndSettle();
  }

  const me = ChatMemberInfo(
    userId: 'me',
    role: ChatRole.admin,
    username: 'abdullah',
    displayName: 'عبدالله',
  );
  const owner = ChatMemberInfo(
    userId: 'owner',
    role: ChatRole.owner,
    username: 'sara',
    displayName: 'سارة',
  );
  const otherAdmin = ChatMemberInfo(
    userId: 'admin2',
    role: ChatRole.admin,
    username: 'omar',
    displayName: 'عمر',
  );
  const member = ChatMemberInfo(
    userId: 'friend',
    role: ChatRole.member,
    username: 'hoda',
    displayName: 'هدى',
  );

  testWidgets('الأدمن مش بيشوف أدوات إدارة أدمن تاني', (tester) async {
    final chat = group(
      myRole: ChatRole.admin,
      members: <ChatMemberInfo>[owner, me, otherAdmin, member],
    );
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await open(tester, repo, chat);

    // صف الأدمن التاني مفيهوش قايمة إدارة: السيرفر بيرفض أي تغيير عليه
    // («only an owner can remove an admin»).
    // الصف بقى `GroupMemberRow` (أرقام الـAPK: 68dp وأفاتار 40) بدل
    // `ListTile`، فالفايندر بيتابع النوع الجديد.
    final row = find.ancestor(
      of: find.text('عمر'),
      matching: find.byType(GroupMemberRow),
    );
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.byType(AppMenuButton<String>)),
      findsNothing,
    );

    // والعضو العادي لسه بيتدار عادي.
    final memberRow = find.ancestor(
      of: find.text('هدى'),
      matching: find.byType(GroupMemberRow),
    );
    expect(
      find.descendant(
        of: memberRow,
        matching: find.byType(AppMenuButton<String>),
      ),
      findsOneWidget,
    );
  });

  testWidgets('المالك بيشوف أدوات إدارة الأدمن', (tester) async {
    final chat = group(
      myRole: ChatRole.owner,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        otherAdmin,
        member,
      ],
    );
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await open(tester, repo, chat);

    // الصف بقى `GroupMemberRow` (أرقام الـAPK: 68dp وأفاتار 40) بدل
    // `ListTile`، فالفايندر بيتابع النوع الجديد.
    final row = find.ancestor(
      of: find.text('عمر'),
      matching: find.byType(GroupMemberRow),
    );
    expect(
      find.descendant(of: row, matching: find.byType(AppMenuButton<String>)),
      findsOneWidget,
    );
  });

  testWidgets('المجموعة الكاملة بتمنع الإضافة من غير نداء للسيرفر',
      (tester) async {
    final members = <ChatMemberInfo>[
      const ChatMemberInfo(
        userId: 'me',
        role: ChatRole.owner,
        username: 'abdullah',
        displayName: 'عبدالله',
      ),
      for (var i = 0; i < 49; i++)
        ChatMemberInfo(
          userId: 'u$i',
          role: ChatRole.member,
          username: 'user$i',
          displayName: 'عضو $i',
        ),
    ];
    final chat = group(myRole: ChatRole.owner, members: members);
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await open(tester, repo, chat);

    // بند «ضيف عضو» بيقول إن المجموعة كاملة ومش بيفتح أي حاجة.
    expect(find.textContaining('الحد الأقصى'), findsOneWidget);
    await tester.tap(find.text('ضيف عضو'));
    await tester.pumpAndSettle();

    expect(find.text('ضيف عضو'), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('addMember')), isEmpty);
    expect(repo.calls.where((c) => c.startsWith('findByUsername')), isEmpty);
  });

  testWidgets('إضافة عضو موجود بالفعل مش بتضيف صف مكرر', (tester) async {
    final chat = group(
      myRole: ChatRole.owner,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        member,
      ],
    );
    final repo = GhostRepository(chats: <ChatSummary>[chat]);
    // النداء بينجح من غير ما يضيف حد (on conflict do nothing في السيرفر).
    await open(tester, repo, chat);

    await tester.tap(find.text('ضيف عضو'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'hoda');
    await tester.tap(find.text('ضيف'));
    await tester.pumpAndSettle();

    // القايمة بتتقرا من السيرفر: العضو مش متكرر، والعدد زي ما هو.
    expect(find.text('عضوان'), findsOneWidget);
    expect(find.textContaining('موجود بالفعل'), findsOneWidget);
  });
}
