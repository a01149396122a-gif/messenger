import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/saved_chat.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// المحفوظات على حساب 212B: الـid المحفوظ محليًا بيشاور على محادثة مش
/// موجودة (أو قديمة خرجت من الصفحة المحمّلة). المطلوب: تتفتح، مش توست.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SavedChat.resetForTest();
  });

  Future<void> pumpList(WidgetTester tester) async {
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
  }

  /// المحفوظات بقت صف في القايمة نفسها (اتشال من قايمة ⋮)، فبنتفتحها
  /// بالدوس على الصف.
  Future<void> openSaved(WidgetTester tester) async {
    await tester.tap(find.text(SavedChat.title).first);
    await tester.pumpAndSettle();
  }

  testWidgets('الـid المحفوظ بيشاور على محادثة موجودة ومش في القايمة: بتفتح',
      (WidgetTester tester) async {
    // المحادثة موجودة على السيرفر باسم المحفوظات، بس مش في القايمة المحمّلة.
    final ChatSummary saved = ChatSummary(
      id: 'saved-1',
      type: ChatType.group,
      title: SavedChat.title,
      myRole: ChatRole.owner,
      seq: 1,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
      ],
      lastMessageText: '',
      lastMessageAt: DateTime(2026, 1, 1),
    );
    // الصف اللي في القايمة نسخة قديمة (id تاني)، والـid المحفوظ محليًا
    // بيشاور على محادثة موجودة على السيرفر بس مش في الصفحة المحمّلة —
    // الفتحة لازم تستخدم الـid المحفوظ.
    final ChatSummary staleRow = ChatSummary(
      id: 'saved-stale',
      type: ChatType.group,
      title: SavedChat.title,
      myRole: ChatRole.owner,
      seq: 1,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
      ],
      lastMessageText: '',
      lastMessageAt: DateTime(2026, 1, 1),
    );
    repo = FakeRepository(chats: <ChatSummary>[directChat(), staleRow]);
    repo.extraChats['saved-1'] = saved;
    await SavedChat.remember('me', 'saved-1');

    await pumpList(tester);
    await openSaved(tester);

    expect(find.text('مش قادر أفتح المحفوظات دلوقتي — جرّب تاني.'), findsNothing,
        reason: 'المحادثة موجودة: لازم تتفتح مش توست');
    expect(repo.calls, contains('loadChat:saved-1'));
    await tester.pump(const Duration(seconds: 91));
  });

  testWidgets('محادثة المحفوظات مالهاش شارة «غير مقروء»',
      (WidgetTester tester) async {
    final ChatSummary saved = ChatSummary(
      id: 'saved-1',
      type: ChatType.group,
      title: SavedChat.title,
      myRole: ChatRole.owner,
      seq: 120,
      unreadCount: 99,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
      ],
      lastMessageText: 'ملاحظة',
      lastMessageAt: DateTime(2026, 12, 20, 12),
    );
    repo = FakeRepository(chats: <ChatSummary>[directChat(), saved]);

    await pumpList(tester);

    expect(find.text('+99'), findsNothing,
        reason: 'محادثة مع نفسك مالهاش «غير مقروء»');
    await tester.pump(const Duration(seconds: 91));
  });
}
