// ميديا مش متحمّلة والتحميل التلقائي مقفول: مربع «نزّل» بنوع المحتوى
// وحجمه، تنزيل بنسبة، وفشل بسبب + «حاول تاني».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auto_download_settings.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/manual_media_box.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatMessage _image(String id, int seq) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: 'صورة',
      type: 'image',
      createdAt: DateTime(2026, 12, 24, 10),
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/p.jpg',
        'name': 'p.jpg',
        'mime': 'image/jpeg',
        'size': 2 * 1024 * 1024,
        'width': 200,
        'height': 200,
      },
    );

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

ChatMessage _voice(String id, int seq) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: 'v.m4a',
      type: 'voice',
      createdAt: DateTime(2026, 12, 24, 10),
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/v.m4a',
        'name': 'v.m4a',
        'mime': 'audio/mp4',
        'size': 48000,
        'duration': 12,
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

Future<FakeRepository> _openChat(
  WidgetTester tester,
  List<ChatMessage> messages,
) async {
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{'chat-1': messages},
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
  final Finder hint = find.text('فهمت');
  if (hint.evaluate().isNotEmpty) {
    await tester.tap(hint.first);
    await _settle(tester);
  }
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // التحميل التلقائي مقفول للصور والفيديو — ده اختيار المستخدم.
    await AutoDownloadSettings.instance.setNetworks(MediaKind.images, <MediaNetwork>{});
    await AutoDownloadSettings.instance.setNetworks(MediaKind.video, <MediaNetwork>{});
    // مفيش ملف في الكاش ومفيش شبكة: أي تنزيل بيفشل.
    MediaCache.debugResolver = (String path, String? bucketId) async => null;
  });

  tearDown(() {
    AutoDownloadSettings.instance.revision.value++;
    MediaCache.debugResolver = null;
  });

  testWidgets('صورة مش متحمّلة: مربع بالنوع والحجم وزرار «نزّل»',
      (tester) async {
    await _openChat(tester, <ChatMessage>[
      message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'شوف الصورة'),
      _image('i1', 2),
    ]);

    expect(find.text('نزّل'), findsOneWidget,
        reason: 'مفيش تحميل تلقائي: لازم يبقى فيه زرار تنزيل');
    expect(find.textContaining('صورة'), findsWidgets);
    expect(find.textContaining('م.ب'), findsWidgets,
        reason: 'الحجم التقريبي بيبان في المربع');
  });

  testWidgets('الدوس على «نزّل» بيفشل بسببه وزرار «حاول تاني»', (tester) async {
    await _openChat(tester, <ChatMessage>[_image('i1', 1)]);
    expect(find.text('نزّل'), findsOneWidget);

    await tester.tap(find.text('نزّل'));
    await _settle(tester);
    await tester.pump(const Duration(milliseconds: 200));
    await _settle(tester);

    expect(find.text(mediaFailureText(VideoFailureReason.offline)), findsOneWidget,
        reason: 'الفشل بيقول سببه (نت) مش «فشل» مبهمة');
    expect(find.text('حاول تاني'), findsOneWidget);
  });

  testWidgets('رسالة صوتية مش متحمّلة: مربع بالنوع والحجم بدل تشغيل صامت',
      (tester) async {
    await _openChat(tester, <ChatMessage>[_voice('v1', 1)]);

    expect(find.textContaining('رسالة صوتية'), findsWidgets,
        reason: 'النوع قبل التنزيل، مش فقاعة صوت بتدوّر على الشبكة');
    expect(find.textContaining('ك.ب'), findsWidgets,
        reason: 'الحجم التقريبي بيبان في المربع');
    expect(find.text('نزّل'), findsOneWidget);
  });
  testWidgets('فيديو مش متحمّل: المصغّرة بتتنزّل والفقاعة بتفضل بمشغّل',
      (tester) async {
    await _openChat(tester, <ChatMessage>[_video('v1', 1)]);

    expect(find.byType(VideoBubble), findsOneWidget,
        reason: 'الفيديو بيفضل فقاعة بمصغّرة وشارة تشغيل، مش مربع نزّل');
    expect(find.text('نزّل'), findsNothing);

  });

}
