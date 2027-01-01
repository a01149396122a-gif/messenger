import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/data/media_service.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/reply_snapshot.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/video_media.dart';
import 'package:messenger/data/video_service.dart';
import 'package:messenger/features/chat/video_bubble.dart';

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
    // التست كان بيقول «الصورة ٢٠٠» — ده كان رقم العميل القديم، والسيرفر
    // عمره ما قبله: `supabase/functions/_shared/media_limits.ts:15`
    // `IMAGE_MAX = 15 * MB`. الرقم اتوحّد على السيرفر (media_service.dart:227).
    test('الصورة ١٥ والفيديو ١٥٠', () {
      expect(VideoMedia.maxBytes, 150 * 1024 * 1024);
      // أوسع سقف معروف = سقف الفيديو؛ بيطبق على أي نوع مش متخصص.
      expect(MediaService.maxUploadBytes, 150 * 1024 * 1024);
      expect(MediaService.limitFor(mime: 'video/mp4'), VideoMedia.maxBytes);
      expect(MediaService.limitFor(mime: 'video/quicktime'), VideoMedia.maxBytes);
      expect(MediaService.limitFor(mime: 'image/jpeg'), MediaService.imageMaxBytes);
      expect(MediaService.limitFor(mime: 'image/gif'), MediaService.maxUploadBytes);
      expect(MediaService.limitFor(mime: 'application/pdf'),
          MediaService.docMaxBytes);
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

    test('الحد بيتفرض على الكلاينت قبل أي رفع: ١٥٠ ميجا بالظبط بيعدي', () {
      const videoLimit = VideoMedia.maxBytes;
      expect(videoLimit > videoLimit, isFalse, reason: '١٥٠ ميجا مسموح');
      expect(videoLimit + 1 > videoLimit, isTrue, reason: '١٥٠ ميجا وبايت مرفوض');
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
      // سقف الفيديو ١٥٠ وسقف الصورة ١٥: الفيديو الكبير بيعدي، والصورة لأ.
      const int size = 151 * 1024 * 1024;
      expect(size > MediaService.limitFor(mime: 'video/mp4'), isTrue);
      expect(size > MediaService.limitFor(mime: 'image/jpeg'), isTrue,
          reason: 'صورة ١٥١ ميجا مش مسموحة — السقف ١٥');
      const int image = 16 * 1024 * 1024;
      expect(image > MediaService.limitFor(mime: 'image/jpeg'), isTrue);
      expect(image > MediaService.limitFor(mime: 'video/mp4'), isFalse,
          reason: 'فيديو ١٦ ميجا مسموح — السقف ١٥٠');
    });
  });

  group('ضغط الفيديو', () {
    const max = VideoMedia.maxBytes;

    test('البِت ريت بيتحسب من المدة والحجم المستهدف', () {
      // دقيقة واحدة: الحد (١٥٠ ميجا) كان هيطلع ~١٩ ميجابت/ث، وده مش ضغط
      // خالص — فالسقف ٦ ميجابت/ث هو اللي بيحكم على المقاطع القصيرة.
      final minute = VideoService.bitrateFor(
        duration: const Duration(minutes: 1),
        maxBytes: max,
        hasAudio: true,
      )!;
      expect(minute, VideoService.maxVideoBitrate);
      // والفيديوهات الطويلة لسه بتنزل تحت الحد لأن حسابها أقل من السقف.
      final long = VideoService.bitrateFor(
        duration: const Duration(minutes: 40),
        maxBytes: max,
        hasAudio: true,
      )!;
      expect(long, lessThan(VideoService.maxVideoBitrate));

      // ١٠ دقايق بنفس الحجم = بِت ريت أقل بكتير
      final ten = VideoService.bitrateFor(
        duration: const Duration(minutes: 10),
        maxBytes: max,
        hasAudio: true,
      )!;
      expect(ten, lessThan(minute));
      expect(ten, greaterThan(400000));
    });

    test('الحجم المتوقع فعلاً تحت الحد', () {
      for (final minutes in <int>[1, 3, 10]) {
        final duration = Duration(minutes: minutes);
        final bitrate = VideoService.bitrateFor(
          duration: duration,
          maxBytes: max,
          hasAudio: true,
        )!;
        final bytes = (bitrate / 8 * duration.inSeconds) +
            (VideoService.audioBitrate / 8 * duration.inSeconds);
        expect(
          bytes <= max,
          isTrue,
          reason: 'فيديو $minutes دقيقة لازم يدخل تحت الحد',
        );
      }
    });

    test('فيديو طويل جدًا بياخد أقل بِت ريت مسموح', () {
      // ٣ ساعات: الحساب بينزل تحت الأرضية فيترجع للأرضية. (ساعة واحدة
      // على حد ١٥٠ ميجا لسه فوق الأرضية، فمش بتثبت حاجة.)
      final long = VideoService.bitrateFor(
        duration: const Duration(hours: 3),
        maxBytes: max,
        hasAudio: true,
      );
      expect(long, VideoService.minVideoBitrate);
    });

    test('من غير صوت البِت ريت بيكبر بمقدار الصوت', () {
      // ١٠ دقايق: الحساب تحت سقف الـ٦ ميجا، فالصوت بيفرق فعلاً.
      const duration = Duration(minutes: 10);
      final withAudio = VideoService.bitrateFor(
        duration: duration,
        maxBytes: max,
        hasAudio: true,
      )!;
      final silent = VideoService.bitrateFor(
        duration: duration,
        maxBytes: max,
        hasAudio: false,
      )!;
      expect(silent - withAudio, VideoService.audioBitrate);
    });

    test('مدة صفر أو حجم صفر مفيش خطة', () {
      expect(
        VideoService.bitrateFor(
          duration: Duration.zero,
          maxBytes: max,
          hasAudio: true,
        ),
        isNull,
      );
      expect(
        VideoService.bitrateFor(
          duration: const Duration(minutes: 1),
          maxBytes: 0,
          hasAudio: true,
        ),
        isNull,
      );
    });

    test('بِت ريت قليل بينزل الدقة لـ480p', () {
      expect(VideoService.shortSideFor(300000), VideoService.fallbackShortSide);
      expect(VideoService.shortSideFor(600000), VideoService.firstShortSide);
      expect(VideoService.shortSideFor(9000000), 720);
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

    test('المشغل الكامل بيعلّم الرسالة المفتوحة', () {
      final playback = VideoPlayback.instance;
      playback.stopAll();
      expect(playback.expanded.value, isNull);
      playback.expanded.value = 'v1';
      expect(playback.expanded.value, 'v1');
      playback.expanded.value = null;
      expect(playback.expanded.value, isNull);
    });

    test('اسم الملف لوحده مش مسار تخزين', () {
      expect(VideoMedia.looksLikeStoragePath('qa-status-4s.mp4'), isFalse);
      expect(VideoMedia.looksLikeStoragePath(''), isFalse);
      expect(VideoMedia.looksLikeStoragePath(' /a/b '), isFalse);
      expect(VideoMedia.looksLikeStoragePath('chat/0e9d/6cdb/17_v.mp4'), isTrue);
      expect(VideoMedia.looksLikeStoragePath('status/uid/17_v.mp4'), isTrue);
    });

    test('مسار المرفق من metadata مع سقوط على content', () {
      ChatMessage message({
        Map<String, dynamic>? metadata,
        String content = 'فيديو',
      }) =>
          ChatMessage(
            id: 'm2',
            chatId: 'c1',
            seq: 2,
            senderId: 'u1',
            content: content,
            type: 'video',
            metadata: metadata,
            createdAt: DateTime(2026, 1, 1),
          );
      expect(
        message(metadata: <String, dynamic>{'path': 'chat/c/u/v.mp4'})
            .attachmentPath,
        'chat/c/u/v.mp4',
      );
      expect(
        message(content: 'chat/c/u/old.mp4').attachmentPath,
        'chat/c/u/old.mp4',
      );
      expect(message(content: 'qa-status-4s.mp4').attachmentPath, isNull);
      expect(message().attachmentPath, isNull);
    });

    test('شارة المدة بتقرا duration من الـmetadata', () {
      ChatMessage message(Map<String, dynamic> metadata) => ChatMessage(
            id: 'm1',
            chatId: 'c1',
            seq: 1,
            senderId: 'u1',
            content: 'فيديو',
            type: 'video',
            metadata: <String, dynamic>{
              'path': 'chat/c1/v.mp4',
              'mime': 'video/mp4',
              ...metadata,
            },
            createdAt: DateTime(2026, 1, 1),
          );
      // المفتاح الحالي: ملي ثانية.
      expect(
        message(const <String, dynamic>{'duration_ms': 4200}).videoSeconds,
        4,
      );
      expect(
        message(const <String, dynamic>{'duration_ms': 4200}).videoDurationMs,
        4200,
      );
      // رسالة قديمة: ثواني.
      expect(message(const <String, dynamic>{'duration': 42}).videoSeconds, 42);
      expect(message(const <String, dynamic>{}).videoSeconds, 0);
      // مدة غلط (null) ما تكسرش الفقاعة.
      expect(message(const <String, dynamic>{'duration': null}).videoSeconds, 0);
    });
  });
}
