import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// المشاركة من «جميع الوسائط».
///
/// قبل الإصلاح: تحديد ٣ صور والضغط على «مشاركة» كان بيبعت الأولى بس ويسيب
/// الباقي في السكوت — والمستخدم يحسب التلاتة اتبعتوا. وعلى الويب كان
/// بيبعت `url: null` للمشاركة، وهي بتقرا البايتس من اللينك، فالمشاركة ما
/// كانتش بتشتغل خالص.
ChatMessage media(String id, int seq) => ChatMessage(
  id: id,
  chatId: 'chat-1',
  seq: seq,
  senderId: 'me',
  content: '',
  type: 'image',
  createdAt: DateTime.now().subtract(Duration(minutes: seq)),
  metadata: <String, dynamic>{'path': 'chat-media/$id', 'mime': 'image/png'},
);

void main() {
  setUp(() {
    MediaCache.debugResolver = (String path, String? bucketId) async =>
        File('test/fixtures/pink.png');
  });
  tearDown(() {
    MediaCache.debugResolver = null;
  });

  Future<FakeRepository> open(WidgetTester tester) async {
    final repo = FakeRepository(
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[media('a', 1), media('b', 2), media('c', 3)],
      },
    );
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
        home: ChatMediaGalleryScreen(
          repository: repo,
          chatId: 'chat-1',
          chatTitle: 'محادثة',
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  Finder tile(String id) => find.byKey(ValueKey<String>('media-tile-$id'));

  testWidgets('أكتر من عنصر محدد: بيقول إن المشاركة لعنصر واحد', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.longPress(tile('a'));
    await tester.pumpAndSettle();
    await tester.tap(tile('b'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('مشاركة'));
    await tester.pumpAndSettle();

    // الرسالة اتغيّرت لما المشاركة المتعددة بقت مدعومة: التطبيق بيحاول
    // يشارك الكل، ولو المنصة مش داعماه بيرجع للأول **ومعاه سبب** —
    // `media_gallery_screen.dart:281`. النص القديم «المشاركة لعنصر واحد بس»
    // مش موجود في الكود خلاص.
    expect(
      find.textContaining('مشاركة أكتر من عنصر مش متاحة هنا'),
      findsOneWidget,
    );
  });

  testWidgets('عنصر واحد: مفيش رسالة «عنصر واحد» والزرار بيعمل حاجة', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.longPress(tile('a'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('مشاركة'));
    await tester.pumpAndSettle();

    expect(find.textContaining('المشاركة لعنصر واحد'), findsNothing);
    // على لينكس مفيش شيت مشاركة، فالنداء بيرجع false وبيطلع توست فشل —
    // المهم إن الزرار وصل لمسار المشاركة بدل ما يفضل ساكت.
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
