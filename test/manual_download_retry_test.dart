// رسالة فشل التنزيل جوه الشات: محاولة تفشل، وإعادة المحاولة تنجح، ورسالة
// الفشل تتشال.
//
// العيب اللي الاختبار ده بيقفله: المربع بيعرض سبب الفشل و«حاول تاني»، ولو
// إعادة المحاولة نجحت كان ممكن سبب الفشل يفضل مرسوم فوق الملف اللي
// اتنزّل فعلًا — المستخدم يفتكر إن التنزيل لسه فاشل ويدوس تاني على الفاضي.
//
// بيتشغل بـ: flutter test test/manual_download_retry_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auto_download_settings.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/domain/models/chat_summary.dart';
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
      createdAt: DateTime(2026, 12, 27, 10),
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/p.jpg',
        'name': 'p.jpg',
        'mime': 'image/jpeg',
        'size': 2 * 1024 * 1024,
        'width': 200,
        'height': 200,
      },
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // التحميل التلقائي مقفول: الميديا بتستنى دوسة المستخدم.
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.images, <MediaNetwork>{});
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.video, <MediaNetwork>{});
  });

  tearDown(() {
    AutoDownloadSettings.instance.revision.value++;
    MediaCache.debugResolver = null;
  });

  testWidgets('فشل ← إعادة محاولة ناجحة: رسالة الفشل بتتشال والمربع بيروح',
      (WidgetTester tester) async {
    // أول محاولة: مفيش ملف في الكاش ومفيش مصدر (فشل). بعد كده الملف بقى
    // موجود: نفس اللي بيحصل لما الشبكة ترجع أو التنزيل يخلص في الخلفية.
    final File file = File('test/fixtures/pink.png');
    bool available = false;
    MediaCache.debugResolver =
        (String path, String? bucketId) async => available ? file : null;

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[_image('i1', 1)],
      },
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await _settle(tester);
    }

    expect(find.text('نزّل'), findsOneWidget);

    // ١) محاولة أولى تفشل: السبب و«حاول تاني».
    await tester.tap(find.text('نزّل'));
    await _settle(tester);
    await tester.pump(const Duration(milliseconds: 200));
    await _settle(tester);

    expect(find.text(mediaFailureText(VideoFailureReason.offline)), findsOneWidget,
        reason: 'الفشل مابيقولش سببه');
    expect(find.text('حاول تاني'), findsOneWidget);

    // ٢) إعادة المحاولة بتنجح: الملف بقى متاح.
    available = true;
    await tester.tap(find.text('حاول تاني'));
    await _settle(tester);
    await tester.pump(const Duration(milliseconds: 200));
    await _settle(tester);

    expect(find.text(mediaFailureText(VideoFailureReason.offline)), findsNothing,
        reason: 'رسالة الفشل فضلت في الشات بعد ما التنزيل نجح');
    expect(find.text('حاول تاني'), findsNothing,
        reason: 'زرار إعادة المحاولة فضل بعد ما الملف اتنزّل');
    expect(find.byType(ManualMediaBox), findsNothing,
        reason: 'المربع لسه بيقول فشل والملف اتنزّل');
  });
}
