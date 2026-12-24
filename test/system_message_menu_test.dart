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
            content: 'أضاف سارة',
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

    expect(find.text('أضاف سارة'), findsOneWidget);

    await tester.longPress(find.text('أضاف سارة'));
    await tester.pumpAndSettle();

    expect(find.text('رد على الرسالة'), findsNothing);
    expect(find.text('تحديد رسايل'), findsNothing);
    // بس القائمة المصغّرة موجودة: «حذف عندي» في الشريط (و«معلومات
    // الرسالة»/«إبلاغ» في ⋮) — قبل كده الضغط المطوّل مكانش بيفتح أي حاجة.
    expect(find.byTooltip('حذف عندي'), findsOneWidget);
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

    expect(find.text('رد على الرسالة'), findsOneWidget);
  });
}
