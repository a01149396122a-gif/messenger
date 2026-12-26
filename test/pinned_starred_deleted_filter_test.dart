import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// رسالة اتشالت للجميع بيفضل صفها على السيرفر بـ`deleted_at` ونصها «—».
/// مكانها مش شريط المثبتات ولا قائمة المحفوظات.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          ChatMessage(
            id: 'm1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'friend',
            content: '—',
            type: 'text',
            createdAt: DateTime.now(),
            deletedAt: DateTime.now(),
          ),
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'رسالة عادية'),
        ],
      },
    );
    repo.pinned['chat-1'] = <String>['m1', 'm2'];
  });

  testWidgets('شريط المثبتات مابيعرضش رسالة محذوفة', (WidgetTester tester) async {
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
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    // المثبتة الظاهرة لازم تكون غير المحذوفة.
    expect(find.text('رسالة عادية'), findsWidgets);
    expect(find.text('—'), findsNothing,
        reason: 'نص الرسالة المحذوفة مايظهرش في شريط المثبتات');
    await tester.pump(const Duration(seconds: 91));
  });
}
