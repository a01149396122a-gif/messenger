import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('رسالة النظام مالهاش قائمة رسالة (مفيش رد ولا تحويل)',
      (tester) async {
    final repo = FakeRepository(
      chats: [groupChat()],
      messages: {
        'group-1': [
          message(
            id: 's1',
            chatId: 'group-1',
            seq: 1,
            senderId: 'friend',
            content: 'أضاف محمد',
            type: 'system',
          ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: groupChat()),
    ));
    await tester.pumpAndSettle();

    // الاسم بيتجمّع من المُرسل: «سارة أضاف محمد» (نفس شكل واتساب، ح-٣).
    expect(find.text('سارة أضاف محمد'), findsOneWidget);

    await tester.longPress(find.text('سارة أضاف محمد'));
    await tester.pumpAndSettle();

    expect(find.text('رد على الرسالة'), findsNothing);
    expect(find.text('تحديد رسايل'), findsNothing);
  });

  testWidgets('رسالة عادية بيفتح لها القائمة عادي', (tester) async {
    final repo = FakeRepository(
      chats: [groupChat()],
      messages: {
        'group-1': [message(id: 'm1', chatId: 'group-1', seq: 1, content: 'كلام')],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: groupChat()),
    ));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('كلام'));
    await tester.pumpAndSettle();

    // القائمة بقت شريط أيقونات (tooltip) مش صفوف نص — زي واتساب. النص
    // الكامل بيظهر في «المزيد». فالبحث بقى بالـtooltip.
    expect(find.byTooltip('رد على الرسالة'), findsOneWidget);
  });
}
