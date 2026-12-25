import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  ChatMessage expiredImage(String id) => ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: 1,
        senderId: 'u2',
        content: '',
        type: 'image',
        createdAt: DateTime.now(),
        metadata: <String, dynamic>{
          'path': 'chat-1/u2/gone.jpg',
          'name': 'gone.jpg',
          'mime': 'image/jpeg',
          'size': 1234,
          'media_expired': true,
        },
      );

  testWidgets('الصورة اللي اتشالت بتتعرض كبديل هادي، مش صورة مكسورة',
      (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[expiredImage('m1')],
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('الصورة دي اتشالت لتوفير المساحة — الرسالة لسه موجودة'),
      findsOneWidget,
    );
    // مفيش حلقة تحميل بتلف للأبد ولا أيقونة صورة مكسورة
    expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
