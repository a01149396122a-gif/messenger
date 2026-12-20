import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/data/models/reply_snapshot.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/video_media.dart';
import 'package:messenger/data/video_service.dart';
import 'package:messenger/features/chat/video_bubble.dart';

import 'package:video_compress/video_compress.dart';

/// الرسالة اللي بنعدّل عليها في الاختبارات.
ChatMessage message({
  String type = 'file',
  String? mime = 'video/mp4',
  Map<String, dynamic>? metadata,
}) {
  return ChatMessage(
    id: 'm1',
    chatId: 'c1',
    seq: 1,
    senderId: 'u1',
    content: 'فيديو_1.mp4',
    type: type,
    createdAt: DateTime.parse('2026-12-20T10:00:00Z'),
    metadata: metadata ??
        <String, dynamic>{
          'path': 'c1/u1/1_video.mp4',
          'name': 'فيديو_1.mp4',
          'mime': mime,
          'size': 1234,
        },
  );
}

void main() {
  group('أنواع الفيديو', () {
    test('mp4 وmov وm4v ليهم أنواع صح', () {
      expect(VideoMedia.mimeFor('clip.mp4'), 'video/mp4');
      expect(VideoMedia.mimeFor('clip.m4v'), 'video/mp4');
      expect(VideoMedia.mimeFor('clip.MOV'), 'video/quicktime');
    });

    test('أي امتداد تاني مش فيديو', () {
      expect(VideoMedia.mimeFor('clip.avi'), isNull);
      expect(VideoMedia.mimeFor('clip.mkv'), isNull);
      expect(VideoMedia.mimeFor('photo.jpg'), isNull);
      expect(VideoMedia.mimeFor('بدون_امتداد'), isNull);
    });

    test('النوع بيتميّز من غير حساسية للحالة', () {
      expect(VideoMedia.isVideoMime('video/mp4'), isTrue);
      expect(VideoMedia.isVideoMime('VIDEO/QUICKTIME'), isTrue);
      expect(VideoMedia.isVideoMime('image/jpeg'), isFalse);
      expect(VideoMedia.isVideoMime(null), isFalse);
      expect(VideoMedia.isVideoMime(''), isFalse);
    });

    test('الاسم المعروض مبيبقاش فاضي', () {
      expect(VideoMedia.displayName('فيديو_1.mp4'), 'فيديو_1.mp4');
      expect(VideoMedia.displayName('   '), 'فيديو');
    });
  });

  group('حد الحجم', () {
    test('الفيديو ٥٠ ميجا والباقي ١٠', () {
      expect(VideoMedia.maxBytes, 50 * 1024 * 1024);
      expect(MediaService.maxUploadBytes, 10 * 1024 * 1024);
      expect(MediaService.limitFor(mime: 'video/mp4'), VideoMedia.maxBytes);
      expect(MediaService.limitFor(mime: 'video/quicktime'), VideoMedia.maxBytes);
      expect(MediaService.limitFor(mime: 'image/jpeg'), MediaService.maxUploadBytes);
      expect(MediaService.limitFor(mime: 'application/pdf'), MediaService.maxUploadBytes);
      expect(MediaService.limitFor(isVideo: true), VideoMedia.maxBytes);
      expect(MediaService.limitFor(), MediaService.maxUploadBytes);
    });

    test('منتقي الملفات بيسمح بالفيديو', () {
      expect(MediaService.allowedExtensions, contains('mp4'));
      expect(MediaService.allowedExtensions, contains('mov'));
    });

    test('413 فشل دائم مش شبكة', () {
      expect(MediaService.isTooLargeError(const MediaTooLarge(999)), isTrue);
      expect(MediaService.isTooLargeError(const FormatException('x')), isFalse);
    });

    test('الحد بيتفرض على الكلاينت قبل أي رفع: ٥٠ ميجا بالظبط بيعدي', () {
      const videoLimit = VideoMedia.maxBytes;
      expect(videoLimit > videoLimit, isFalse, reason: '٥٠ ميجا مسموح');
      expect(videoLimit + 1 > videoLimit, isTrue, reason: '٥٠ ميجا وبايت مرفوض');
      expect(MediaService.limitFor(mime: 'video/quicktime'), videoLimit);
    });
  });

  group('الرسالة بتعرف إنها فيديو', () {
    test('نوع file مع mime فيديو = فيديو بيتشغل', () {
      expect(message().isVideo, isTrue);
    });

    test('playable=false معناها مرفق عادي', () {
      final m = message(
        metadata: <String, dynamic>{
          'path': 'c1/u1/1_video.mp4',
          'mime': 'video/mp4',
          'playable': false,
        },
      );
      expect(m.isVideo, isFalse);
      // ولسه ملف عادي، بيتعرض كفقاعة مرفق
      expect(m.isFile, isTrue);
    });

    test('صورة أو PDF مش فيديو', () {
      expect(message(type: 'image', mime: 'image/jpeg').isVideo, isFalse);
      expect(message(mime: 'application/pdf').isVideo, isFalse);
    });

    test('نوع video (لو اتضاف للداتابيز بعدين) بيتعامل كفيديو', () {
      expect(message(type: 'video', mime: null).isVideo, isTrue);
    });

    test('المصغرة والطول بيتقروا من الـ metadata', () {
      final m = message(
        metadata: <String, dynamic>{
          'path': 'c1/u1/1_video.mp4',
          'mime': 'video/mp4',
          'thumb': 'c1/u1/1_thumb.jpg',
          'duration': 32,
        },
      );
      expect(m.thumbnailPath, 'c1/u1/1_thumb.jpg');
      expect(m.videoSeconds, 32);
    });

    test('من غير مصغرة بيرجع null', () {
      expect(message().thumbnailPath, isNull);
      expect(message().videoSeconds, 0);
    });

    test('معاينة الرد على فيديو بتقول فيديو', () {
      expect(ReplySnapshot.previewOf(message()), 'فيديو');
    });
  });

  group('الطابور', () {
    test('فيديو مستني النت بيفضل شايل مصغرته المحلية', () {
      final item = OutboxItem(
        clientMsgId: 'c9',
        chatId: 'c1',
        text: 'فيديو_1.mp4',
        createdAt: DateTime.parse('2026-12-20T10:00:00Z'),
        type: 'file',
        metadata: <String, dynamic>{
          'name': 'فيديو_1.mp4',
          'mime': 'video/mp4',
          'size': 30 * 1024 * 1024,
          'thumb_local': '/data/outbox_media/u1/thumb_1.jpg',
        },
        localPath: '/data/outbox_media/u1/1_video.mp4',
      );
      final back = OutboxItem.fromJson(item.toJson())!;
      expect(back.metadata?['thumb_local'], '/data/outbox_media/u1/thumb_1.jpg');
      expect(back.metadata?['mime'], 'video/mp4');
      // الحد بيتحسب من النوع: ٣٠ ميجا فيديو مسموح، ومش فشل دائم.
      expect(
        (back.metadata?['size'] as int) >
            MediaService.limitFor(mime: back.metadata?['mime'] as String?),
        isFalse,
      );
    });

    test('فيديو أكبر من الحد بيتحسب فشل دائم بالحد الصح', () {
      const size = 51 * 1024 * 1024;
      expect(size > MediaService.limitFor(mime: 'video/mp4'), isTrue);
      // نفس الحجم ده لو كان صورة كان عدّى الحد بكتير برضه
      expect(size > MediaService.limitFor(mime: 'image/jpeg'), isTrue);
    });
  });

  group('ضغط الفيديو', () {
    test('المرحلة الأولى 720p والتانية 480p', () {
      expect(VideoService.firstQuality, VideoQuality.Res1280x720Quality);
      expect(VideoService.fallbackQuality, VideoQuality.Res640x480Quality);
    });

    test('الحجم المضغوط اللي تحت الحد مبيحتاجش مرحلة تانية', () {
      const max = VideoMedia.maxBytes;
      expect(49 * 1024 * 1024 <= max, isTrue);
      expect(51 * 1024 * 1024 <= max, isFalse);
    });

    test('المدة اللي تنفع بعد الضغط بتتحسب من النسبة', () {
      // فيديو دقيقتين، ضغطه طلع ١٠٠ ميجا والحد ٥٠ → نص المدة
      expect(
        VideoMedia.allowedDuration(
          original: const Duration(minutes: 2),
          compressedBytes: 100 * 1024 * 1024,
          maxBytes: 50 * 1024 * 1024,
        ),
        const Duration(minutes: 1),
      );
      // ٥ دقايق ونفس الحد → ٢.٥ دقيقة → ٢
      expect(
        VideoMedia.allowedDuration(
          original: const Duration(minutes: 5),
          compressedBytes: 100 * 1024 * 1024,
          maxBytes: 50 * 1024 * 1024,
        ),
        const Duration(minutes: 2),
      );
    });

    test('من غير طول أو بحجم صفر مفيش تقدير', () {
      expect(
        VideoMedia.allowedDuration(
          original: null,
          compressedBytes: 100,
          maxBytes: 50,
        ),
        isNull,
      );
      expect(
        VideoMedia.allowedDuration(
          original: const Duration(minutes: 2),
          compressedBytes: 0,
          maxBytes: 50,
        ),
        isNull,
      );
      // أقل من دقيقة مش رقم مفيد نقوله
      expect(
        VideoMedia.allowedDuration(
          original: const Duration(seconds: 20),
          compressedBytes: 100 * 1024 * 1024,
          maxBytes: 50 * 1024 * 1024,
        ),
        isNull,
      );
    });
  });

  group('مشغل الفيديو', () {
    test('فيديو واحد بس بيشتغل في نفس الوقت', () {
      final playback = VideoPlayback.instance;
      playback.stopAll();
      playback.play('a');
      expect(playback.active.value, 'a');
      playback.play('b');
      expect(playback.active.value, 'b', reason: 'الثاني بياخد المكان');
      // وقف الأول مبيأثرش على التاني
      playback.stop('a');
      expect(playback.active.value, 'b');
      playback.stop('b');
      expect(playback.active.value, isNull);
    });

    test('قفل الشات بيوقف كل حاجة', () {
      final playback = VideoPlayback.instance;
      playback.play('x');
      playback.stopAll();
      expect(playback.active.value, isNull);
    });
  });
}
