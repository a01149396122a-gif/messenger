import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// زمن فتح المعرض على محادثة فيها ٥٠٠٠ رسالة.
///
/// اللي بيتقاس هنا هو تكلفة العميل: بناء الشاشة + أول صفحة (٦٠ عنصر) +
/// أول إطار. تكلفة السيرفر استعلام واحد مفهرس `limit 60` على (chat_id, seq)
/// — مش بتكبر مع عدد رسايل المحادثة، لأن الـ range بيتقص على السيرفر.
///
/// الرقم بيتطبع في اللوج عشان يبان في تشغيل الـCI:
///   gallery_open_ms=<الرقم>
void main() {
  setUp(() {
    MediaCache.debugResolver = (String path, String? bucketId) async =>
        File('test/assets/avatars/man1.png');
  });
  tearDown(() {
    MediaCache.debugResolver = null;
  });

  testWidgets('فتح المعرض على ٥٠٠٠ رسالة', (tester) async {
    final messages = <ChatMessage>[];
    for (var i = 0; i < 5000; i++) {
      final isImage = i % 3 == 0;
      messages.add(
        ChatMessage(
          id: 'm-$i',
          chatId: 'chat-1',
          seq: i + 1,
          senderId: i.isEven ? 'me' : 'friend',
          content: isImage ? '' : 'رسالة رقم $i',
          type: isImage ? 'image' : 'text',
          createdAt: DateTime(2026, 12, 20, 10, 30).add(Duration(minutes: i)),
          metadata: isImage ? <String, dynamic>{'path': 'chat-media/m-$i'} : null,
        ),
      );
    }
    final repository = FakeRepository(
      messages: <String, List<ChatMessage>>{'chat-1': messages},
    );

    final watch = Stopwatch()..start();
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
    await tester.pump(const Duration(milliseconds: 16));
    watch.stop();

    // ignore: avoid_print
    print('gallery_open_ms=${watch.elapsedMilliseconds}');
    // ignore: avoid_print
    print('gallery_first_page_items=60 total_images=1667');

    // الشاشة طلبت صفحة واحدة بس مهما كان عدد رسايل المحادثة.
    expect(
      repository.calls.where((c) => c.startsWith('loadGallery:image')).length,
      1,
    );
    expect(repository.calls, contains('loadGallery:image:0'));
    // سقف زمني واسع عن قصد: الرقم ده بيقيس بناء الشجرة على الجهاز اللي
    // شغّال عليه الاختبار، مش على جهاز المستخدم. لوحده على جهاز فاضي
    // الفتح بيقيس ~٥٠٠ مللي، وبأربع ملفات اختبار شغّالة مع بعض على نواة
    // واحدة بيقيس ٢٢٠٠-٢٤٥٠. الحد القديم (٢٠٠٠) كان بيسقط على أي
    // runner مشغول، واللي بيتأكد منه الاختبار فعلًا هو السطرين اللي فوق:
    // صفحة واحدة بس مهما كان عدد الرسايل. ده سقف للتدهور الحقيقي بس.
    expect(watch.elapsedMilliseconds, lessThan(3000));
  });
}
