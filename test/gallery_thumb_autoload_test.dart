// المصغّرات استثناء مقصود: بتتنزّل حتى والتحميل التلقائي مقفول، عشان
// المعرض يبان صور مش مربعات رمادية. الملف الأصلي بيفضل بالدوس.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auto_download_settings.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/features/chat/cached_media_image.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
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
        'path': 'chat-media/chat-1/me/$id.mp4',
        'name': '$id.mp4',
        'mime': 'video/mp4',
        'size': 2400000,
        'thumb': 'chat-media/chat-1/me/$id-thumb.jpg',
        'duration_ms': 14000,
      },
    );

ChatMessage _imageWithThumb(String id, int seq) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: 'صورة',
      type: 'image',
      createdAt: DateTime(2026, 12, 24, 10),
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/$id.jpg',
        'name': '$id.jpg',
        'mime': 'image/jpeg',
        'size': 2 * 1024 * 1024,
        'thumb': 'chat-media/chat-1/me/$id-thumb.jpg',
      },
    );

ChatMessage _imageNoThumb(String id, int seq) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: 'صورة',
      type: 'image',
      createdAt: DateTime(2026, 12, 24, 10),
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/$id.jpg',
        'name': '$id.jpg',
        'mime': 'image/jpeg',
        'size': 2 * 1024 * 1024,
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MediaCache.debugResolver = (String path, String? bucketId) async =>
        File('test/assets/avatars/man1.png');
  });

  tearDown(() {
    AutoDownloadSettings.instance.revision.value++;
    MediaCache.debugResolver = null;
  });

  Future<void> openGallery(
    WidgetTester tester,
    List<ChatMessage> messages,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: ChatMediaGalleryScreen(
          repository: FakeRepository(
            messages: <String, List<ChatMessage>>{'chat-1': messages},
          ),
          chatId: 'chat-1',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
  }

  testWidgets('مصغّرة الفيديو في المعرض بتتنزّل رغم إن التحميل التلقائي مقفول',
      (tester) async {
    // المستخدم قافل الفيديو خالص: الملف الأصلي مش هيتنزّل غير بالدوس.
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.video, <MediaNetwork>{});

    await openGallery(tester, <ChatMessage>[_video('vid-1', 1)]);
    // الفيديو مش في تبويب الصور: بنبدّل لتاب الفيديو بالشريحة.
    await tester.tap(
      find.byKey(const ValueKey<String>('gallery-chip-video')),
      warnIfMissed: false,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    final List<CachedMediaImage> images =
        tester.widgetList<CachedMediaImage>(find.byType(CachedMediaImage)).toList();
    expect(images, isNotEmpty, reason: 'شبكة الفيديو فيها مصغّرات');
    final CachedMediaImage thumb =
        images.firstWhere((CachedMediaImage w) => w.path.contains('-thumb.jpg'));
    expect(thumb.alwaysLoad, isTrue,
        reason: 'المصغّرة بتتنزّل من غير دوس عشان الشبكة تبان صور');
  });

  testWidgets('صورة ليها مصغّرة: البلاطة بتعرض المصغّرة وتتنزّل من غير دوس',
      (tester) async {
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.images, <MediaNetwork>{});

    await openGallery(tester, <ChatMessage>[_imageWithThumb('img-1', 1)]);

    final List<CachedMediaImage> images =
        tester.widgetList<CachedMediaImage>(find.byType(CachedMediaImage)).toList();
    expect(images, isNotEmpty);
    final CachedMediaImage tile =
        images.firstWhere((CachedMediaImage w) => w.path.contains('-thumb.jpg'));
    expect(tile.alwaysLoad, isTrue,
        reason: 'المصغّرة بتتنزّل من غير دوس — الأصل هو اللي مستني الدوس');
  });

  testWidgets('صورة قديمة من غير مصغّرة: البلاطة بتستنى الدوس',
      (tester) async {
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.images, <MediaNetwork>{});

    await openGallery(tester, <ChatMessage>[_imageNoThumb('img-1', 1)]);

    final List<CachedMediaImage> images =
        tester.widgetList<CachedMediaImage>(find.byType(CachedMediaImage)).toList();
    expect(images, isNotEmpty);
    expect(images.every((CachedMediaImage w) => !w.alwaysLoad), isTrue,
        reason: 'مسار البلاطة هنا هو الملف الأصلي: مفيش تنزيل من غير دوس');
  });
}
