import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// رسالة وسائط للاختبار: نفس شكل الصف اللي جاي من السيرفر.
ChatMessage media({
  required String id,
  required int seq,
  required String type,
  String? mime,
  String? name,
  int size = 0,
  String content = '',
}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: content,
      type: type,
      createdAt: DateTime(2026, 12, 20, 10, 30),
      metadata: <String, dynamic>{
        'path': 'chat-media/$id',
        if (mime != null) 'mime': mime,
        if (name != null) 'name': name,
        if (size > 0) 'size': size,
      },
    );

void main() {
  // صور المعرض بتتقري من ملف حقيقي بدل الشبكة: من غير الهوك ده الودجت
  // بيحاول ينزّل في الاختبار، والاختبار بيسقط على plugin مش موجود.
  setUp(() {
    MediaCache.debugResolver = (String path, String? bucketId) async =>
        File('test/assets/avatars/man1.png');
  });
  tearDown(() {
    MediaCache.debugResolver = null;
  });

  FakeRepository repositoryWith(List<ChatMessage> messages) => FakeRepository(
        messages: <String, List<ChatMessage>>{'chat-1': messages},
      );

  Future<void> openGallery(WidgetTester tester, FakeRepository repository) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: ChatMediaGalleryScreen(repository: repository, chatId: 'chat-1'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
  }

  testWidgets('المعرض بيفتح على تبويب الصور وبيجيب صفحة واحدة بس',
      (tester) async {
    final repository = repositoryWith(<ChatMessage>[
      for (var i = 0; i < 5; i++)
        media(id: 'img-$i', seq: i + 1, type: 'image'),
      media(id: 'file-1', seq: 10, type: 'file', mime: 'application/pdf', name: 'عقد.pdf', size: 2048),
      media(id: 'video-1', seq: 11, type: 'file', mime: 'video/mp4', name: 'مقطع.mp4'),
      media(id: 'link-1', seq: 12, type: 'text', content: 'https://example.com/article'),
      media(id: 'voice-1', seq: 13, type: 'voice'),
    ]);

    await openGallery(tester, repository);

    expect(find.textContaining('صور'), findsWidgets);
    // الطلب الأول: صفحة الصور من أول عنصر.
    expect(repository.calls, contains('loadGallery:image:0'));
    // خمس صور في المحادثة → العدّاد في التبويب بيقول ٥.
    expect(find.textContaining('٥'), findsWidgets);
  });

  testWidgets('تبويب الملفات بيعرض الاسم والحجم والتاريخ', (tester) async {
    final repository = repositoryWith(<ChatMessage>[
      media(id: 'file-1', seq: 1, type: 'file', mime: 'application/pdf', name: 'عقد.pdf', size: 2048),
      media(id: 'video-1', seq: 2, type: 'file', mime: 'video/mp4', name: 'مقطع.mp4'),
    ]);

    await openGallery(tester, repository);
    // التاب بس — عنوان الشاشة «الوسائط والملفات» فيه نفس الكلمة.
    await tester.tap(
      find.descendant(
        of: find.byType(TabBar),
        matching: find.text('ملفات'),
      ),
    );
    // تبديل التاب أنيميشن (300ms): قبل ما يخلص الصفحة الجديدة بتكون
    // offstage وfind.text الافتراضي بيتخطاها.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(repository.calls, contains('loadGallery:file:0'));
    expect(find.text('عقد.pdf'), findsOneWidget);
    // الفيديو مش في تبويب الملفات — الـmime هو اللي بيفرّق.
    expect(find.text('مقطع.mp4'), findsNothing);
  });

  testWidgets('التمرير لآخر الصفحة بيجيب الصفحة اللي بعدها', (tester) async {
    final repository = repositoryWith(<ChatMessage>[
      for (var i = 0; i < 150; i++)
        media(id: 'img-$i', seq: i + 1, type: 'image'),
    ]);

    await openGallery(tester, repository);
    expect(repository.calls.where((c) => c.startsWith('loadGallery:image')).length, 1);

    // الشبكة بقت CustomScrollView (مجموعات باليوم) بدل GridView واحد.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    // الصفحة التانية بتتقرا بالـcursor: «اللي قبل آخر seq شفناه» — مش
    // بإزاحة 60، لأن الإزاحة بتزح مع أي صورة جديدة توصل وبتكرر/تسقط عناصر.
    expect(repository.calls, contains('loadGallery:image:seq:91'));
  });

  testWidgets('محادثة فاضية بتقول مفيش صور', (tester) async {
    final repository = repositoryWith(<ChatMessage>[
      media(id: 'link-1', seq: 1, type: 'text', content: 'https://example.com'),
    ]);

    await openGallery(tester, repository);

    expect(find.text('مفيش صور في المحادثة دي'), findsOneWidget);
  });
}
