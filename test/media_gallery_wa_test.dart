import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// مطابقة شاشة «جميع الوسائط» مع الفيديو المرجعي: شريط شرائح قابل
/// للتمرير، وبلاطات روابط بتعرض نص اللينك وأيقونة لينك وبتفتح اللينك.
ChatMessage media(
  String id,
  int seq, {
  String type = 'image',
  String content = '',
  String? mime,
  String? name,
  DateTime? at,
}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: content,
      type: type,
      createdAt: at ?? DateTime.now().subtract(Duration(minutes: seq)),
      metadata: <String, dynamic>{
        'path': 'chat-media/$id',
        if (mime != null) 'mime': mime,
        if (name != null) 'name': name,
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    MediaCache.debugResolver = (String path, String? bucketId) async =>
        File('test/assets/avatars/man1.png');
  });
  tearDown(() {
    MediaCache.debugResolver = null;
  });

  Future<void> open(WidgetTester tester, FakeRepository repo) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: ChatMediaGalleryScreen(repository: repo, chatId: 'chat-1'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
  }

  testWidgets('شريط الشرائح: خمس شرائح بترتيب الفيديو وقابل للتمرير',
      (tester) async {
    await open(
      tester,
      FakeRepository(messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[media('img-1', 1)],
      }),
    );

    expect(find.text('الصور'), findsOneWidget);
    expect(find.text('مقاطع الفيديو'), findsOneWidget);
    expect(find.text('مستندات'), findsOneWidget);
    expect(find.text('روابط'), findsOneWidget);

    // آخر شريحتين برّه الشاشة على 412: الشريط بيتسحب أفقيًا لحد ما يبانوا.
    await tester.drag(
      find.byKey(const ValueKey<String>('gallery-chips')),
      const Offset(260, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('ملصقات'), findsOneWidget);
    expect(find.text('صوت'), findsOneWidget);

    // شريط أفقي (سكرول) مش TabBar ثابت.
    final ListView strip = tester.widget<ListView>(
      find.byKey(const ValueKey<String>('gallery-chips')),
    );
    expect(strip.scrollDirection, Axis.horizontal);
    expect(find.byType(TabBar), findsNothing);
  });

  testWidgets('شريحة الملصقات بتحمّل نوع sticker', (tester) async {
    final repo = FakeRepository(messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        media('st-1', 1, type: 'sticker'),
        media('img-1', 2),
      ],
    });
    await open(tester, repo);
    await tester.drag(
      find.byKey(const ValueKey<String>('gallery-chips')),
      const Offset(260, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('gallery-chip-sticker')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(repo.calls, contains('loadGallery:sticker:0'));
    expect(find.byKey(const ValueKey<String>('media-tile-st-1')),
        findsOneWidget);
  });

  testWidgets('شريحة اللينكات بتحمّل الروابط وبتعرض نص اللينك وأيقونته',
      (tester) async {
    final repo = FakeRepository(messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        media('link-1', 2,
            type: 'text', content: 'https://chat.whatsapp.com/ABC123'),
        media('img-1', 1),
      ],
    });
    await open(tester, repo);

    await tester.tap(find.byKey(const ValueKey<String>('gallery-chip-link')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(repo.calls, contains('loadGallery:link:0'));
    expect(find.text('https://chat.whatsapp.com/ABC123'), findsOneWidget);
    expect(find.byIcon(Icons.link_rounded), findsWidgets);
  });

  testWidgets('بلاطة اللينك بتفتح اللينك فعلًا', (tester) async {
    final List<String> launched = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (MethodCall call) async {
        if (call.method == 'launch') {
          final Map<Object?, Object?> args =
              call.arguments as Map<Object?, Object?>;
          launched.add(args['url']! as String);
          return true;
        }
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        null,
      );
    });

    final repo = FakeRepository(messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        media('link-1', 2,
            type: 'text', content: 'https://chat.whatsapp.com/ABC123'),
      ],
    });
    await open(tester, repo);
    await tester.tap(find.byKey(const ValueKey<String>('gallery-chip-link')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('media-tile-link-1')));
    await tester.pumpAndSettle();

    expect(launched, <String>['https://chat.whatsapp.com/ABC123']);
  });

  testWidgets('الضغط المطول على بلاطة لينك بيدخل وضع التحديد',
      (tester) async {
    final repo = FakeRepository(messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        media('link-1', 2, type: 'text', content: 'https://example.com/x'),
      ],
    });
    await open(tester, repo);
    await tester.tap(find.byKey(const ValueKey<String>('gallery-chip-link')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    await tester.longPress(
        find.byKey(const ValueKey<String>('media-tile-link-1')));
    await tester.pumpAndSettle();

    expect(find.text('١'), findsOneWidget);
    expect(find.byTooltip('إلغاء التحديد'), findsOneWidget);
  });
}
