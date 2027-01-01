import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/push_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الإشعارات والقفل مع بعض: الدوس على إشعار والتطبيق مقفول لازم **ما**
/// يفتحش المحادثة (وبالتالي ما يبعتش علامة قراءة) قبل ما المستخدم يفتح القفل.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final AppLockService lock = AppLockService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await lock.resetForTest();
    await lock.load();
  });

  Future<void> pumpList(WidgetTester tester, FakeRepository repo) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('إشعار والتطبيق مقفول: المحادثة بتستنى لحد الفتح',
      (tester) async {
    await lock.enableWithPin('4821');
    lock.lockNow();
    expect(lock.isLocked, isTrue);

    final chat = directChat();
    final repo = FakeRepository(chats: <dynamic>[chat].cast());
    await pumpList(tester, repo);

    PushService.instance.openChat(chat.id);
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsNothing,
        reason: 'مينفعش تفتح محادثة ورا شاشة القفل');

    await lock.unlockWithPin('4821');
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsOneWidget,
        reason: 'بعد فتح القفل المحادثة اللي جت من الإشعار تفتح');
  });

  testWidgets('من غير قفل: الإشعار بيفتح المحادثة على طول', (tester) async {
    final chat = directChat();
    final repo = FakeRepository(chats: <dynamic>[chat].cast());
    await pumpList(tester, repo);

    PushService.instance.openChat(chat.id);
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsOneWidget);
  });
}
