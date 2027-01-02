// لون علامة القايمة: لازم يكون **نفس لون الفقاعة** لما الرسالة تتقري،
// والرمادي لما تتبعت/توصل. الباج الأصلي: `colors.primary` = أخضر #21C063
// في القايمة، و`statusRead` = أزرق #53BDEB في الفقاعة — حالة واحدة بلونين.
//
// بيتشغل بـ: flutter test test/chat_list_tick_color_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Future<ChatSummary> chatWith(
  FakeRepository repo, {
  required int otherRead,
  int otherDelivered = 0,
}) async {
  final String me = repo.me.id;
  return ChatSummary(
    id: 'c1',
    type: ChatType.direct,
    title: 'سارة',
    myRole: ChatRole.member,
    seq: 10,
    lastSenderId: me,
    lastMessageText: 'آخر رسالة',
    lastMessageAt: DateTime(2026, 12, 20, 4, 29),
    members: <ChatMemberInfo>[
      ChatMemberInfo(
          userId: me,
          role: ChatRole.member,
          username: 'me',
          displayName: 'أنا',
          lastReadSeq: 10),
      ChatMemberInfo(
          userId: 'other',
          role: ChatRole.member,
          username: 'other',
          displayName: 'سارة',
          lastReadSeq: otherRead,
          lastDeliveredSeq: otherDelivered),
    ],
  );
}

Future<AppChatColors> pumpList(WidgetTester tester, int otherRead,
    {int delivered = 0}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final FakeRepository repo = FakeRepository();
  final ChatSummary c =
      await chatWith(repo, otherRead: otherRead, otherDelivered: delivered);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: ChatListScreen(
      repository: FakeRepository(chats: <ChatSummary>[c]),
      auth: AuthService(),
      me: repo.me,
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));

  final BuildContext ctx = tester.element(find.byType(ChatListScreen));
  return AppChatColors.of(ctx);
}


/// نفس اللي `SupabaseChatRepository.fillDeliveredSeqs` بيعمله: `copyWith`
/// بالمembers بس بعد قراءة `last_delivered_seq`. الغرض: نتأكد إن العلامة
/// ما بتختفيش بعد الـ`setState` اللي بيحصل بعد أول فريم.
class _DeliveredRepo extends FakeRepository {
  _DeliveredRepo({required super.chats, required this.meId});

  final String meId;

  @override
  Future<List<ChatSummary>> fillDeliveredSeqs(List<ChatSummary> chats) async {
    return <ChatSummary>[
      for (final ChatSummary chat in chats)
        chat.copyWith(
          members: <ChatMemberInfo>[
            for (final ChatMemberInfo m in chat.members)
              ChatMemberInfo(
                userId: m.userId,
                role: m.role,
                username: m.username,
                displayName: m.displayName,
                lastReadSeq: m.lastReadSeq,
                lastDeliveredSeq: 10,
              ),
          ],
        ),
    ];
  }
}

void _extraMain() {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('اتقريت: ✓✓ بلون الفقاعة (statusRead) مش لون التطبيق',
      (WidgetTester tester) async {
    final AppChatColors colors = await pumpList(tester, 10);

    final Finder tick = find.byIcon(Icons.done_all_rounded);
    expect(tick, findsOneWidget, reason: 'العلامة لازم تظهر لما آخر رسالة منّي');

    final Icon icon = tester.widget<Icon>(tick);
    expect(icon.color, colors.statusRead);
  });


  testWidgets('العلامة بتفضل بعد fillDeliveredSeqs (مش بتختفي بعد أول فريم)',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakeRepository base = FakeRepository();
    final ChatSummary c = await chatWith(base, otherRead: 9);
    final _DeliveredRepo repo =
        _DeliveredRepo(chats: <ChatSummary>[c], meId: base.me.id);
    // ١) المنطق الأول: التحويل نفسه بيسيب العلامة؟
    final List<ChatSummary> filled = await repo.fillDeliveredSeqs(<ChatSummary>[c]);
    expect(filled.single.lastSenderId, base.me.id);
    expect(filled.single.seq, c.seq);
    expect(filled.single.lastMessageTickFor(base.me.id),
        isNot(ChatLastMessageTick.none),
        reason: 'التحويل نفسه ضيّع العلامة (منطق)');
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: base.me,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byIcon(Icons.done_all_rounded), findsOneWidget,
        reason: 'العلامة اختفت بعد ما fillDeliveredSeqs رجّع القايمة');
  });

  testWidgets('اتوصلت بس: ✓✓ رمادي (مش أزرق)', (WidgetTester tester) async {
    // ✓✓ رمادي = وصل للطرف التاني (lastDeliveredSeq) ومحدش قراه لسه.
    final AppChatColors colors = await pumpList(tester, 9, delivered: 10);

    final Finder tick = find.byIcon(Icons.done_all_rounded);
    expect(tick, findsOneWidget);
    final Icon icon = tester.widget<Icon>(tick);
    expect(icon.color, colors.secondaryText);
    expect(icon.color, isNot(colors.statusRead));
  });

  testWidgets('رسالة لسه في الطابور: ⏱ رمادية في القايمة',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakeRepository base = FakeRepository();
    final ChatSummary c = await chatWith(base, otherRead: 10);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: FakeRepository(chats: <ChatSummary>[c]),
        auth: AuthService(),
        me: base.me,
        pendingChatIds: <String>{c.id},
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final Finder clock = find.byIcon(Icons.schedule_rounded);
    expect(clock, findsOneWidget, reason: 'الرسالة المستنية لازم يكون عليها ⏱');
    expect(find.byIcon(Icons.done_all_rounded), findsNothing,
        reason: 'ساعة واحدة بس — مش ✓✓ معاها');
    final Icon icon = tester.widget<Icon>(clock);
    expect(icon.color, AppChatColors.of(
            tester.element(find.byType(ChatListScreen))).secondaryText);
  });

  testWidgets('الجروب: ✓✓ أزرق من group_min_read_seq', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakeRepository base = FakeRepository();
    final ChatSummary c = ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: 'فريق',
      myRole: ChatRole.member,
      seq: 7,
      lastSenderId: base.me.id,
      lastMessageText: 'آخر رسالة',
      lastMessageAt: DateTime(2026, 12, 20, 4, 29),
      // الـview بيبعت أقل قراءة عند الأعضاء التانيين، والأعضاء نفسهم
      // بيرجعوا من غير قراءة في الجروبات.
      groupMinReadSeq: 7,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
            userId: base.me.id,
            role: ChatRole.member,
            username: 'me',
            displayName: 'أنا',
            lastReadSeq: 7),
        const ChatMemberInfo(
            userId: 'other',
            role: ChatRole.member,
            username: 'other',
            displayName: 'سارة'),
      ],
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: FakeRepository(chats: <ChatSummary>[c]),
        auth: AuthService(),
        me: base.me,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final Finder tick = find.byIcon(Icons.done_all_rounded);
    expect(tick, findsOneWidget, reason: 'كل الأعضاء قرأوا فالمفروض ✓✓');
    final BuildContext ctx = tester.element(find.byType(ChatListScreen));
    expect(tester.widget<Icon>(tick).color, AppChatColors.of(ctx).statusRead);
  });
}
