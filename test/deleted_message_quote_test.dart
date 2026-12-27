// الرسالة المتمسوحة: مفيش اقتباس ولا نوع ميديا، «تم حذف هذه الرسالة» بس.
//
// من لقطة حقيقية على ٣٣٦: فقاعة متمسوحة في شات فردي كانت بتوري اسم المرسل
// (أخضر) + «صورة» + «تم حذف هذه الرسالة». الاسم و«صورة» دول صندوق الاقتباس
// بتاع الرد، وكان بيفضل مرسوم بعد الحذف.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('رد متمسوح على صورة: مفيش «صورة» ولا اسم صاحب الأصل',
      (tester) async {
    final ChatMessage original = ChatMessage(
      id: 'm1',
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: 'صورة',
      type: 'image',
      createdAt: DateTime(2026, 12, 27, 9),
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/friend/p.jpg',
        'name': 'p.jpg',
        'mime': 'image/jpeg',
        'size': 2048,
      },
    );
    final ChatMessage deletedReply = ChatMessage(
      id: 'm2',
      chatId: 'chat-1',
      seq: 2,
      senderId: 'me',
      content: 'رد على الصورة',
      type: 'text',
      createdAt: DateTime(2026, 12, 27, 10),
      deletedAt: DateTime(2026, 12, 27, 11),
      replyTo: 'm1',
    );
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[original, deletedReply],
      },
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
      ),
    ));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }

    expect(find.text('تم حذف هذه الرسالة'), findsOneWidget,
        reason: 'الرسالة المتمسوحة لازم تبان');
    expect(find.text('صورة'), findsNothing,
        reason: 'نوع الميديا لسه ظاهر على الرسالة المتمسوحة');
    expect(find.text('رد على الصورة'), findsNothing,
        reason: 'محتوى الرسالة المتمسوحة لسه ظاهر');
  });
}
