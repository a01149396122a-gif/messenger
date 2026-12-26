import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('الضغط على هيدر الجروب بيفتح شاشة المعلومات بالأعضاء',
      (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[groupChat()]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: groupChat()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('الشلة'));
    await tester.pumpAndSettle();

    expect(find.byType(GroupInfoScreen), findsOneWidget);
    expect(find.text('معلومات المجموعة'), findsOneWidget);
    // الشاشة بقت ٣ تابات، والعداد في تاب الأعضاء.
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.text('عضوين'), findsOneWidget);
    // الأدوار ظاهرة تحت كل عضو.
    // الأدوار بقت شارة «مشرف مجموعة»/«مالك المجموعة».
    expect(find.textContaining('مالك المجموعة'), findsWidgets);
    // أزرار الإدارة موجودة للأدمن.
    expect(find.text('ضيف عضو'), findsOneWidget);
    // أنا المالك وفيه عضو تاني في groupChat() → الخروج متاح: بختار مين
    // ياخد الملكية، والسيرفر بيعمل التسليم والخروج في نداء واحد. قبل كده
    // كان الزرار معطّل بـ«عيّن أدمن تاني الأول» وأول أدمن بياخد الملكية
    // من غير ما حد يسأله.
    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('الإعدادات'),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('مغادرة المجموعة'), findsOneWidget);
    expect(find.text('هتفضل تقدر ترجع لو حد ضافك'), findsOneWidget);
  });

  testWidgets('عضو عادي: بيشوف الخروج ومش بيشوف أزرار الإدارة', (tester) async {
    final chat = ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'الشلة',
      myRole: ChatRole.member,
      seq: 2,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(userId: 'friend', role: ChatRole.owner, username: 'sara', displayName: 'سارة'),
        ChatMemberInfo(userId: 'me', role: ChatRole.member, username: 'abdullah', displayName: 'عبدالله'),
      ],
      lastMessageText: 'أهلاً',
      lastMessageAt: DateTime(2026, 12, 20, 10, 30),
    );
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('الشلة'));
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('الإعدادات'),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('مغادرة المجموعة'), findsOneWidget);
    expect(find.text('هتفضل تقدر ترجع لو حد ضافك'), findsOneWidget);

    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('الأعضاء'),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('أضف عضو'), findsNothing);
  });

  testWidgets('«شيله» بينادي removeMember فعلًا', (tester) async {
    final chat = ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'الشلة',
      myRole: ChatRole.admin,
      seq: 2,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(userId: 'friend', role: ChatRole.owner, username: 'sara', displayName: 'سارة'),
        ChatMemberInfo(userId: 'me', role: ChatRole.admin, username: 'abdullah', displayName: 'عبدالله'),
        ChatMemberInfo(userId: 'u3', role: ChatRole.member, username: 'omar', displayName: 'عمر'),
      ],
      lastMessageText: 'أهلاً',
      lastMessageAt: DateTime(2026, 12, 21, 1, 0),
    );
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: GroupInfoScreen(repository: repo, chat: chat, me: repo.me),
      ),
    ));
    await tester.pumpAndSettle();

    // كارت وصف المجموعة زوّد طول الهيدر، فبنمرّر لحد صف عمر قبل ما
    // نفتح قائمته.
    await tester.scrollUntilVisible(
      find.text('عمر'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    // قائمة عمر → «شيله من المجموعة» → تأكيد.
    // الشاشة بقت أطول (كارت الوسائط فوق الأعضاء)، فصف العضو ممكن يبقى تحت
    // حدود الشاشة في مقاس التست: بنزوّد ليه الأول بدل ما الدوس يضيع.
    // منيو صف العضو مش منيو الهيدر اللي بقى موجود كمان.
    final rowMenu = find.descendant(
      of: find.byType(GroupMemberRow),
      matching: find.byIcon(Icons.more_vert),
    );
    await tester.ensureVisible(rowMenu.last);
    await tester.pumpAndSettle();
    await tester.tap(rowMenu.last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('شيله من المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شيله'));
    await tester.pumpAndSettle();

    expect(
      repo.calls.any((c) => c.startsWith('removeMember:u3')),
      isTrue,
      reason: 'الزرار لازم ينادي الريبو، مش يقفل الديالوج بس',
    );
  });
}
