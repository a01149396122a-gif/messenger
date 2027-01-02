// الفيديو الذكي جوه الشات: تشغيل تلقائي صامت للفيديو الباين، وقوف عند
// الخروج، ومفيش restart لما الشات يعيد البناء.
//
// البلجن مش موجود في الاختبار، فالمتحكم مش بيتجهّز؛ اللي بيتقاس هو القرار:
// مين اتطلب منه يشتغل، وصامت ولا لأ، وبيقف إمتى.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/video_bubble.dart';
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
      createdAt: DateTime(2026, 12, 24, 9, 15),
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/clip.mp4',
        'name': 'clip.mp4',
        'mime': 'video/mp4',
        'size': 2400000,
        'thumb': 'chat-media/chat-1/me/thumb.jpg',
        'duration_ms': 14000,
      },
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    VideoPlayback.instance.stopAll();
    ChatScreen.debugAutoplaySweeps = 0;
    ChatScreen.debugAutoplayTrace = <String>[];
  });
  tearDown(() {
    VideoPlayback.instance.stopAll();
    ChatScreen.debugAutoplayTrace = null;
  });

  /// آخر لفة مسح، مكتوبة — عشان الفشل يقول «ليه» مش بس «مش شغال».
  String trace() => (ChatScreen.debugAutoplayTrace ?? <String>[]).join(' | ');

  testWidgets('الفيديو الباين بيتشغل تلقائيًا وصامت', (tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'شوف ده'),
          _video('v1', 2),
        ],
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

    expect(VideoPlayback.instance.active.value, 'v1',
        reason: 'الفيديو اللي في الشاشة بيبدأ لوحده — ${trace()}');
    expect(VideoPlayback.instance.muted.value, isTrue,
        reason: 'التشغيل التلقائي صامت');
  });

  testWidgets('الخروج من الشات بيوقف الفيديو', (tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[_video('v1', 1)]},
    );
    // نفس مقاس الشاشة الحقيقي زي تست التشغيل: `_refreshAutoplay` بيحسب
    // «الفيديو الباين» جوه حزام ١٨٪–٨٢٪ من ارتفاع الشاشة، وعلى مقاس
    // الاختبار الافتراضي (٦٠٠) الفيديو بيقع تحت الحزام فمش بيتحسب باين.
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(ChatScreen(repository: repo, me: repo.me, chat: directChat())),
    );
    await _settle(tester);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);
    // المسح لازم يكون اشتغل أصلًا؛ من غيره الفشل بيرجع لسبب تاني خالص
    // (مقاس/تمرير) مش لقرار التشغيل.
    expect(ChatScreen.debugAutoplaySweeps, greaterThan(0),
        reason: 'مسح التشغيل التلقائي ماشتغلش خالص');
    expect(VideoPlayback.instance.active.value, 'v1',
        reason: 'فيديو لوحده في الشات — ${trace()}');
    await tester.pumpWidget(_app(const SizedBox.shrink()));
    await _settle(tester);
    expect(VideoPlayback.instance.active.value, isNull);
  });

  testWidgets('إعادة البناء مش بتعمل restart للفيديو الشغال', (tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'شوف ده'),
          _video('v1', 2),
        ],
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
    expect(VideoPlayback.instance.active.value, 'v1');

    // رسالة جديدة توصل: الشات يعيد البناء، والفيديو ما يتقطّعش.
    await tester.pumpWidget(
      _app(ChatScreen(repository: repo, me: repo.me, chat: directChat())),
    );
    await _settle(tester);
    expect(VideoPlayback.instance.active.value, 'v1',
        reason: 'نفس الفيديو، مش تشغيل من الأول — ${trace()}');
  });

  test('الكتم حالة مشتركة: التشغيل التلقائي بيكتم، والزرار بيفتح الصوت', () {
    VideoPlayback.instance.stopAll();
    expect(VideoPlayback.instance.muted.value, isTrue);
    VideoPlayback.instance.playMuted('v1');
    expect(VideoPlayback.instance.active.value, 'v1');
    expect(VideoPlayback.instance.muted.value, isTrue);
    VideoPlayback.instance.muted.value = false;
    expect(VideoPlayback.instance.muted.value, isFalse,
        reason: 'دوسة الصوت بتفتح الصوت على طول');
    VideoPlayback.instance.stopAll();
    expect(VideoPlayback.instance.muted.value, isTrue,
        reason: 'القفل بيرجّع الصامت الافتراضي');
  });
}
