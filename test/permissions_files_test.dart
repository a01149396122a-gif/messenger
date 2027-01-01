import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/video_media.dart';

/// الأذونات والملفات: صيغ الصور، حد الحجم، ومفتاح كاش الفيديو.
///
/// كل اللي هنا منطق خالص (من غير جهاز ولا قناة native) عشان يفضل محروس
/// لو حد لمس المسارات دي بعدين.
void main() {
  group('صيغ الصور الجاية من المعرض', () {
    test('JPG/PNG/WebP بتتبعت زي ما هي', () {
      for (final name in <String>[
        'IMG_20260101.jpg',
        'photo.JPEG',
        'shot.png',
        'sticker.webp',
      ]) {
        expect(
          MediaService.planForImageName(name),
          ImagePickPlan.asIs,
          reason: name,
        );
      }
    });

    test('GIF بيتساب زي ما هو (التحويل بيضيّع الأنيميشن)', () {
      expect(MediaService.planForImageName('funny.gif'), ImagePickPlan.asIs);
    });

    test('HEIC/HEIF/AVIF/BMP/TIFF بتتحول JPEG قبل الرفع', () {
      for (final name in <String>[
        'IMG_0001.HEIC',
        'photo.heif',
        'image.avif',
        'scan.bmp',
        'scan.tiff',
      ]) {
        expect(
          MediaService.planForImageName(name),
          ImagePickPlan.transcode,
          reason: name,
        );
      }
    });

    test('اسم من غير امتداد بيتحاول يتحول بدل ما يتبعت بنوع غلط', () {
      expect(MediaService.planForImageName('photo'), ImagePickPlan.transcode);
      expect(MediaService.planForImageName('photo.'), ImagePickPlan.transcode);
    });

    test('الامتداد بيتقري صح مهما كان شكل الاسم', () {
      expect(MediaService.extensionOf('a.b.c.JPG'), 'jpg');
      expect(MediaService.extensionOf('اسم.صورة'), 'صورة');
      expect(MediaService.extensionOf('noext'), '');
      expect(MediaService.extensionOf('trailing.'), '');
    });
  });

  group('حد المرفق', () {
    // السقف اتوحّد على السيرفر: `media_limits.ts:15` `IMAGE_MAX = 15MB`.
    // الرقم القديم (٢٠٠) كان عميل بس، والسيرفر كان بيرفض ٤١٣ بعد الرفع.
    test('الصورة ١٥ ميجا والفيديو ١٥٠', () {
      expect(MediaService.maxUploadBytes, 150 * 1024 * 1024);
      expect(MediaService.maxUploadMb, 150);
      expect(MediaService.limitFor(mime: 'image/jpeg'), MediaService.imageMaxBytes);
      expect(MediaService.limitFor(mime: 'image/gif'), MediaService.imageMaxBytes);
      // الصوت والمستند على حدود السيرفر، مش على سقف الصورة.
      expect(MediaService.limitFor(mime: 'application/pdf'),
          MediaService.docMaxBytes);
      expect(MediaService.limitFor(mime: 'audio/mp4'),
          MediaService.audioMaxBytes);
      expect(MediaService.limitFor(isVideo: true), 150 * 1024 * 1024);
      expect(MediaService.limitFor(mime: 'video/mp4'), 150 * 1024 * 1024);
    });

    test('رسالة «الملف كبير» بتقول الحد الحقيقي مش ١٠ ميجا', () {
      final message = MediaService.permanentUploadMessage(
        MediaTooLarge(200 * 1024 * 1024),
      );
      // حد غير معروف للخطأ = أوسع سقف معروف (الفيديو ١٥٠)، مش رقم مخترع.
      expect(message.contains('١٥٠'), isTrue, reason: message);
      expect(message.contains('١٠ ميجا'), isFalse, reason: message);
    });

    test('خطأ 413 من التخزين بيتعامل كفشل دائم', () {
      expect(MediaService.isTooLargeError(const MediaTooLarge(1)), isTrue);
      expect(MediaService.isTooLargeError(StateError('network')), isFalse);
    });
  });

  group('مفتاح كاش الفيديو', () {
    const path = 'chat/chat-1/user-2/1700000000000_clip.mp4';

    test('القراءة من الكاش بتستخدم نفس مفتاح الكتابة', () {
      // التنزيل بيكتب بـ keyFor(path, bucketId: 'chat-media')؛ القراءة
      // كانت بتدوّر بمفتاح من غير باكت، فالملف كان بيتنزّل كل مرة.
      expect(
        MediaCache.storageKeyFor(path, null),
        MediaCache.keyFor(path, bucketId: MediaCache.bucket),
      );
      expect(
        MediaCache.storageKeyFor(path, null),
        isNot(MediaCache.keyFor(path)),
        reason: 'لو بقوا زي بعض يبقى فيه نسختين من نفس الفيديو على القرص',
      );
    });

    test('باكت صريح بيغيّر المفتاح', () {
      expect(
        MediaCache.storageKeyFor(path, MediaCache.stickerBucket),
        isNot(MediaCache.storageKeyFor(path, null)),
      );
    });
  });

  group('دفتر التليفونات', () {
    test('النتيجة بتفرّق بين الإذن المرفوض والدفتر الفاضي', () {
      const denied =
          ContactsReadResult(names: <String, String>{}, denied: true);
      const empty =
          ContactsReadResult(names: <String, String>{}, denied: false);
      expect(denied.denied, isTrue);
      expect(empty.denied, isFalse);
    });
  });

  group('الفيديو', () {
    test('mp4 وmov أنواعهم صح ومش octet-stream', () {
      expect(VideoMedia.mimeFor('clip.mp4'), 'video/mp4');
      expect(VideoMedia.mimeFor('clip.MOV'), 'video/quicktime');
      expect(VideoMedia.mimeFor('clip.m4v'), 'video/mp4');
      expect(VideoMedia.mimeFor('clip.mkv'), isNull);
    });
  });
}
