import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// **المشاركة بتاخد أول عنصر اتحدد، مش أول عنصر في الشبكة.**
///
/// العيب اللي كان: `_firstSelected` كان بيلف على العناصر المحمّلة (الأحدث
/// الأول) وبيرجّع أول واحد منها موجود في التحديد. فلو المستخدم حدد الأقدم
/// الأول وبعده الأحدث، كان بيتبعت له الأحدث — مش اللي اختاره الأول.
///
/// التست بيثبت الترتيب من المسار الحقيقي: بيحدد عنصرين بترتيب **معاكس**
/// لترتيب الشبكة، وبعدها بيقيس المسار اللي الشاشة طلبته من الكاش قبل
/// المشاركة.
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
  final List<String> requested = <String>[];

  setUp(() {
    requested.clear();
    MediaCache.debugResolver = (String path, String? bucketId) async {
      requested.add(path);
      return File('test/fixtures/pink.png');
    };
  });

  tearDown(() {
    MediaCache.debugResolver = null;
  });

  Future<void> open(WidgetTester tester) async {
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
  }

  Finder tile(String id) => find.byKey(ValueKey<String>('media-tile-$id'));

  testWidgets('تحديد الأقدم ثم الأحدث: بيتبعت الأقدم (أول اختيار)', (
    WidgetTester tester,
  ) async {
    await open(tester);
    // الشبكة بترتيب الأحدث الأول (c, b, a). بنحدد «a» الأول، وبعده «c».
    await tester.longPress(tile('a'));
    await tester.pumpAndSettle();
    await tester.tap(tile('c'));
    await tester.pumpAndSettle();

    // الصور المصغّرة بتقرأ الملفات كمان، فبنصفّر السجل بعد ما الشاشة
    // تستقر — اللي بيتسجل بعد كده هو اللي المشاركة طلبته.
    requested.clear();
    await tester.tap(find.byTooltip('مشاركة'));
    await tester.pumpAndSettle();

    expect(requested, isNotEmpty, reason: 'المشاركة لازم تكون طلبت ملف');
    expect(requested.first, 'chat-media/a');
  });

  testWidgets('تحديد الأحدث ثم الأقدم: بيتبعت الأحدث (أول اختيار)', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.longPress(tile('c'));
    await tester.pumpAndSettle();
    await tester.tap(tile('a'));
    await tester.pumpAndSettle();

    requested.clear();
    await tester.tap(find.byTooltip('مشاركة'));
    await tester.pumpAndSettle();

    expect(requested, isNotEmpty, reason: 'المشاركة لازم تكون طلبت ملف');
    expect(requested.first, 'chat-media/c');
  });
}
