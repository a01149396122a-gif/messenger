import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/message_details_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  final message = ChatMessage(
    id: 'm1',
    chatId: 'chat-1',
    seq: 1,
    senderId: 'friend',
    content: '',
    type: 'image',
    createdAt: DateTime(2026, 12, 24, 21, 7),
    expiresAt: DateTime(2026, 12, 25, 21, 7),
    metadata: <String, dynamic>{
      'path': 'chat-media/m1',
      'mime': 'image/jpeg',
      'size': 1258291,
      'name': 'صورة.jpg',
    },
  );

  testWidgets('details', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: MessageDetailsScreen(
          message: message,
          senderName: 'باسم',
          deliveryLabel: 'اتقرت',
          privateReplyTo: 'سارة',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/zzd_details.png'),
    );
  });
}
