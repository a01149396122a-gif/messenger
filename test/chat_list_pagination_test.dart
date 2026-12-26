import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// قايمة المحادثات كانت بتقف عند عدد `boot_snapshot` (١٠ محادثات في القياس)
/// ومابتحمّلش الباقي: `_hasMoreChats` كان بيتحسب من عدد صفوف اللقطة،
/// فالترقيم بيتقفل قبل ما يبدأ. والاختبار ده بيثبت إن القايمة بتوصل لآخر
/// محادثة في الحساب.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  List<ChatSummary> manyChats(int count) => <ChatSummary>[
        for (int i = 0; i < count; i++)
          ChatSummary(
            id: 'chat-$i',
            type: ChatType.direct,
            title: 'محادثة $i',
            myRole: ChatRole.owner,
            seq: 3,
            members: const <ChatMemberInfo>[
              ChatMemberInfo(
                  userId: 'me',
                  role: ChatRole.owner,
                  username: 'abdullah',
                  displayName: 'عبدالله'),
              ChatMemberInfo(
                  userId: 'friend',
                  role: ChatRole.member,
                  username: 'sara',
                  displayName: 'سارة'),
            ],
            lastMessageText: 'آخر رسالة',
            lastMessageAt: DateTime(2026, 12, 20, 12, 0)
                .subtract(Duration(minutes: i)),
          ),
      ];

  testWidgets('لقطة قصيرة من السيرفر مابتقفلش الترقيم',
      (WidgetTester tester) async {
    repo = FakeRepository(chats: manyChats(120));
    // السيرفر بيرجّع ١٠ محادثات في اللقطة بس.
    repo.bootSnapshotResult = BootSnapshot(
      chats: manyChats(10),
      flags: <String, ChatFlags>{},
    );

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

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
        me: repo.me,
      ),
    ));
    await tester.pumpAndSettle();

    // ١٠ في اللقطة بس؛ الباقي لازم ييجي بالتمرير.
    // بنمرّر لحد ما كل الحساب (١٢٠) يتحمّل. القايمة lazy، فالمهم هو
    // الصفحات اللي اتطلبت مش وجود نص آخر صف في الشجرة.
    for (int i = 0; i < 60; i++) {
      if (repo.calls.contains('loadChats:110')) break;
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
    }

    expect(repo.calls, contains('loadChats:10'),
        reason: 'الصفحة التانية بتكمّل من آخر ما اللقطة وقفت عنده');
    expect(repo.calls, contains('loadChats:110'),
        reason: 'لازم نوصل لآخر محادثة في الحساب (١٢٠)');
    await tester.pump(const Duration(seconds: 91));
  });
}
