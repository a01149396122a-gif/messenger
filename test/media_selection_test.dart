import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// ١) البلاطة كانت ميتة قبل ما صورتها المصغّرة تترسم (عيب وظيفي):
///    الجيستشر بـ`deferToChild`، والصورة اللي لسه بتتحمّل مش هدف لمس،
///    فالدوسة كانت بتعدي على الـScrollable من غير ما تفتح العارض.
/// ٢) وضع التحديد: الضغط المطول بيحوّل الشريط العلوي للشاشة الأم
///    (قفل + عدّاد + مشاركة/حذف)، والدوسة بتحدد/تشيل.
ChatMessage media(String id, int seq,
        {String type = 'image', int seconds = 0}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: '',
      type: type,
      createdAt: DateTime.now().subtract(Duration(minutes: seq)),
      metadata: <String, dynamic>{
        'path': 'chat-media/$id',
        if (type == 'file') 'mime': 'video/mp4',
        if (seconds > 0) 'duration': seconds,
      },
    );

void main() {
  setUp(() {
    MediaCache.debugResolver = (String path, String? bucketId) async =>
        File('test/fixtures/pink.png');
  });
  tearDown(() {
    MediaCache.debugResolver = null;
  });

  Future<FakeRepository> open(
    WidgetTester tester, {
    List<ChatMessage>? messages,
  }) async {
    final repo = FakeRepository(
      messages: <String, List<ChatMessage>>{
        'chat-1': messages ??
            <ChatMessage>[media('a', 1), media('b', 2), media('c', 3)],
      },
    );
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

  testWidgets('البلاطة بتفتح العارض قبل ما الصورة المصغّرة تترسم', (tester) async {
    await open(tester);
    expect(tile('a').hitTestable(), findsOneWidget);

    await tester.tap(tile('a'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MediaViewer), findsOneWidget);
  });

  testWidgets('الضغط المطول بيفتح وضع التحديد بعدّاد 1', (tester) async {
    await open(tester);
    expect(find.text('جميع الوسائط'), findsOneWidget);

    await tester.longPress(tile('a'));
    await tester.pumpAndSettle();

    expect(find.text('١'), findsOneWidget);
    expect(find.byTooltip('إلغاء التحديد'), findsOneWidget);
    expect(find.byTooltip('مشاركة'), findsOneWidget);
    expect(find.byTooltip('حذف'), findsOneWidget);
    expect(find.text('جميع الوسائط'), findsNothing);
  });

  testWidgets('الدوسة بتزوّد العدّاد وبتشيل التحديد لما تفضل لوحدها',
      (tester) async {
    await open(tester);
    await tester.longPress(tile('a'));
    await tester.pumpAndSettle();
    await tester.tap(tile('b'));
    await tester.pumpAndSettle();
    expect(find.text('٢'), findsOneWidget);

    await tester.tap(tile('a'));
    await tester.pumpAndSettle();
    expect(find.text('١'), findsOneWidget);

    await tester.tap(tile('b'));
    await tester.pumpAndSettle();
    expect(find.text('جميع الوسائط'), findsOneWidget);
  });

  testWidgets('القفل بيرجّع الشريط لعنوان الشاشة', (tester) async {
    await open(tester);
    await tester.longPress(tile('a'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إلغاء التحديد'));
    await tester.pumpAndSettle();
    expect(find.text('جميع الوسائط'), findsOneWidget);
    expect(find.byTooltip('حذف'), findsNothing);
  });

  testWidgets('الحذف بيوصل للريبو لكل عنصر محدد', (tester) async {
    final repo = await open(tester);
    await tester.longPress(tile('a'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('حذف'));
    await tester.pumpAndSettle();

    // **بقى فيه تأكيد قبل الحذف الجماعي** (media_gallery_screen.dart:318):
    // «حذف للجميع» بيتنفّذ فورًا ومفيش تراجع، فتحديد غلطة واحدة كان بيشيل
    // صور من عند كل اللي في المحادثة. التست كان بيفترض حذف على الطول.
    expect(find.text('حذف للجميع'), findsOneWidget,
        reason: 'لازم يسأل الأول');
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c.startsWith('deleteMessage')).length, 1);
    expect(find.text('جميع الوسائط'), findsOneWidget);
  });

  testWidgets('شارة مدة الفيديو 32dp زي أوفرلاي الـAPK', (tester) async {
    await open(tester, messages: <ChatMessage>[
      // الفيك بيرجّع الفيديو في تبويب «فيديو» لما النوع file والميم فيديو.
      media('v', 1, type: 'file', seconds: 95),
    ]);
    await tester.tap(find.byKey(const ValueKey<String>('gallery-chip-video')));
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('videotile=${tile('v').evaluate().length}');
    final badge = find.byKey(const ValueKey<String>('video-badge'));
    expect(badge, findsOneWidget);
    expect(tester.getSize(badge).height, 32);
  });
}
