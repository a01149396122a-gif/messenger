// عرض فقاعة الفيديو = عرض الفيديو، مش ٥٢٠ ثابت.
//
// العيب اللي كان: سطر الميتا تحت الميديا ملفوف في `Align` من غير
// `widthFactor`، فبياخد أقصى عرض متاح (سقف الفقاعة ٥٢٠ على الويب) —
// والفقاعة كلها بتتفرّد معاه، فالفيديو ٢٢٠ بيقعد في فقاعة ٥٢٠ ويسيب
// فراغ أخضر جنبه.
//
// القياس هنا هو نفسه اللي بيتقاس في المتصفح (`getBoundingClientRect`):
// مقاس الودجت بعد الـlayout.
//
// بيتشغل بـ: flutter test test/video_bubble_width_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('فقاعة الفيديو بعرض الفيديو مش بسقف الفقاعة', (tester) async {
    // نفس مقاس الفحص: نافذة عريضة (سقف الفقاعة ٥٢٠ بيتفعّل عندها).
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final video = ChatMessage(
      id: 'v1',
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: 'clip.mp4',
      type: 'file',
      metadata: const <String, dynamic>{
        'mime': 'video/mp4',
        'name': 'clip.mp4',
        'size': 1024,
      },
      createdAt: DateTime(2026, 12, 20, 10, 0),
    );
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[video],
      },
    );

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

    final Finder bubble = find.byType(VideoBubble);
    expect(bubble, findsOneWidget, reason: 'الفقاعة ما اترسمتش');

    final Size videoSize = tester.getSize(bubble);
    // العمود اللي جوه الفقاعة: عرضه هو عرض محتوى الفقاعة (اللي بقى ٥٢٠
    // غلط قبل الإصلاح).
    final Size contentSize = tester.getSize(
      find.ancestor(of: bubble, matching: find.byType(Column)).first,
    );

    debugPrint('MEASURE video=${videoSize.width}x${videoSize.height} '
        'bubbleContent=${contentSize.width}x${contentSize.height}');

    expect(contentSize.width, lessThanOrEqualTo(videoSize.width + 40),
        reason: 'فقاعة ${contentSize.width}px لفيديو ${videoSize.width}px: '
            'الفراغ الزيادة ده هو العيب');
  });
}
