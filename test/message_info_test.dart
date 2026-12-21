import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/message_delivery.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/message_info_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// «معلومات الرسالة»: التفاصيل اللي كانت في الداتا ومش معروضة.
Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('القائمة فيها «معلومات الرسالة» وتفتح شيت فيه وقتها وحالتها',
      (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'تفاصيلي'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('تفاصيلي'));
    await tester.pumpAndSettle();

    final item = find.text('معلومات الرسالة');
    expect(item, findsOneWidget);
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();

    // وقت الإرسال (٢٠/١٢/٢٠٢٦ في fake_repository) وحالة القراءة.
    expect(find.textContaining('٢٠/١٢/٢٠٢٦'), findsOneWidget);
    expect(find.text('الحالة'), findsOneWidget);
    expect(find.text('النوع'), findsOneWidget);
  });

  test('نص الحالة بيتطابق مع العلامات اللي في الفقاعة', () {
    expect(deliveryStateLabel(DeliveryState.sent), 'اتبعتت');
    expect(deliveryStateLabel(DeliveryState.delivered), 'وصلت');
    expect(deliveryStateLabel(DeliveryState.read), 'اتقرت');
    expect(deliveryStateLabel(DeliveryState.failed), contains('فشلت'));
  });

  test('حجم المرفق بالعربي', () {
    expect(readableSize(0), '');
    expect(readableSize(512), '٥١٢ بايت');
    expect(readableSize(2048), '٢ ك.ب');
    expect(readableSize(3 * 1024 * 1024), '٣.٠ م.ب');
  });
}
