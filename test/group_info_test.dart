import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/models/chat_summary.dart';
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
    expect(find.text('معلومات المحادثة'), findsOneWidget);
    expect(find.text('الأعضاء (2)'), findsOneWidget);
    // الأدوار ظاهرة تحت كل عضو.
    expect(find.textContaining('مالك'), findsWidgets);
    // أزرار الإدارة والخروج موجودة للأدمن.
    expect(find.text('أضف عضو'), findsOneWidget);
    // أنا المالك الوحيد في groupChat() → مينفعش أخرج (الداتابيز بترفض).
    expect(find.text('خروج من المجموعة'), findsNothing);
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

    expect(find.text('خروج من المجموعة'), findsOneWidget);
    expect(find.text('أضف عضو'), findsNothing);
  });
}
