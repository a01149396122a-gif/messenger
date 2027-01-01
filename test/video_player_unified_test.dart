// مشغّل فيديو واحد: الفقاعة في الشات والمعرض بيفتحوا نفس المشغّل الكامل
// (ViewerVideoPane اللي جوه العارض)، ومن نفس الثانية اللي وقف عندها.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/features/chat/video_viewer_launch.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatMessage _video(String id, int seq) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: 'clip.mp4',
      type: 'file',
      createdAt: DateTime(2026, 12, 24, 10),
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/clip.mp4',
        'name': 'clip.mp4',
        'mime': 'video/mp4',
        'size': 2400000,
        'thumb': 'chat-media/chat-1/me/thumb.jpg',
        'duration_ms': 14000,
      },
    );

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('زرار التوسيع في الفقاعة بيفتح مشغّل العارض نفسه',
      (tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[_video('v1', 1)],
      },
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(ChatScreen(repository: repo, me: repo.me, chat: directChat())),
    );
    await _settle(tester);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);

    final Finder expand = find.byIcon(Icons.open_in_full_rounded);
    expect(expand, findsWidgets, reason: 'زرار التكبير مش موجود');
    await tester.tap(expand.first);
    await _settle(tester);

    expect(find.byType(ViewerVideoPane), findsOneWidget,
        reason: 'الفقاعة لازم تفتح المشغّل الكامل اللي في العارض');
    expect(find.byType(VideoBubble), findsNothing,
        reason: 'الشات اتغطى بالعارض، مش مشغّل تاني فوقه');
  });

  testWidgets('العارض بيفتح الفيديو من نفس الثانية اللي وقف عندها',
      (tester) async {
    const Duration stopped = Duration(seconds: 7);
    await tester.pumpWidget(_app(
      Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => openVideoViewer(
                context,
                _video('v1', 1),
                position: stopped,
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await _settle(tester);

    final ViewerVideoPane pane =
        tester.widget<ViewerVideoPane>(find.byType(ViewerVideoPane));
    expect(pane.startAt, stopped,
        reason: 'نفس اللحظة اللي الفيديو وقف عندها في الفقاعة');
    expect(pane.path, 'chat-media/chat-1/me/clip.mp4');
  });
}
