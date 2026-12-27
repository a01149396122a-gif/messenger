import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/video_media.dart';
import 'package:messenger/data/media_storage.dart';

/// تخزين وهمي: بيرجّع اللي اتحددله ويسجّل النداءات.
class _FakeStorage implements MediaStorage {
  _FakeStorage({this.url, this.bytes, this.name = 'fake'});

  final String? url;
  final List<int>? bytes;
  final String name;

  final List<String> calls = <String>[];

  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  }) async {
    calls.add('upload');
    onProgress?.call(1);
    return '$name/$chatId/$uid/${media.name}';
  }

  @override
  Future<MediaUrl?> readUrl(String path) async {
    calls.add('readUrl');
    if (url == null) return null;
    return MediaUrl(
      url: url!,
      provider: name,
      expiresAt: DateTime.now().add(const Duration(minutes: 15)),
    );
  }

  @override
  Future<List<int>?> download(String path) async {
    calls.add('download');
    return bytes;
  }

  @override
  Future<void> delete(String path) async {
    calls.add('delete');
  }
}

void main() {
  group('FallbackMediaStorage', () {
    test('الرفع بيروح للمزوّد الأساسي (B2) مش للقديم', () async {
      final primary = _FakeStorage(name: 'b2');
      final legacy = _FakeStorage(name: 'supabase');
      final storage = FallbackMediaStorage(primary: primary, legacy: legacy);

      final media = PickedMedia(
        file: File('/tmp/does-not-matter.webp'),
        name: 'a.webp',
        mime: 'image/webp',
        size: 10,
      );
      final path = await storage.upload(chatId: 'c1', uid: 'u1', media: media);

      expect(path, startsWith('b2/c1/u1/'));
      expect(primary.calls, <String>['upload']);
      expect(legacy.calls, isEmpty);
    });

    test('القراءة بتجرّب B2 الأول', () async {
      final primary = _FakeStorage(url: 'https://b2/x', name: 'b2');
      final legacy = _FakeStorage(url: 'https://sb/x', name: 'supabase');
      final storage = FallbackMediaStorage(primary: primary, legacy: legacy);

      final media = await storage.readUrl('chat/c1/u1/a.webp');

      expect(media?.url, 'https://b2/x');
      expect(primary.calls, <String>['readUrl']);
      expect(legacy.calls, isEmpty);
    });

    test('لو B2 رجّع null بترجع للملفات القديمة في سوبابيز', () async {
      final primary = _FakeStorage(name: 'b2');
      final legacy = _FakeStorage(url: 'https://sb/x', name: 'supabase');
      final storage = FallbackMediaStorage(primary: primary, legacy: legacy);

      final media = await storage.readUrl('chat/c1/u1/old.webp');

      expect(media?.url, 'https://sb/x');
      expect(media?.provider, 'supabase');
      expect(primary.calls, <String>['readUrl']);
      expect(legacy.calls, <String>['readUrl']);
    });

    test('التنزيل كمان بيرجع لسوبابيز لو B2 مش لاقي الملف', () async {
      final primary = _FakeStorage(name: 'b2');
      final legacy = _FakeStorage(bytes: <int>[1, 2, 3], name: 'supabase');
      final storage = FallbackMediaStorage(primary: primary, legacy: legacy);

      final bytes = await storage.download('chat/c1/u1/old.webp');

      expect(bytes, <int>[1, 2, 3]);
      expect(primary.calls, <String>['download']);
      expect(legacy.calls, <String>['download']);
    });
  });

  test('legacy unprefixed chat objects bypass the B2 signer', () async {
    final primary = _FakeStorage(name: 'b2');
    final legacy =
        _FakeStorage(url: 'https://sb/legacy', bytes: [1], name: 'supabase');
    final storage = FallbackMediaStorage(primary: primary, legacy: legacy);
    expect((await storage.readUrl('c1/u1/old.webp'))?.provider, 'supabase');
    expect(await storage.download('c1/u1/old.webp'), [1]);
    expect(primary.calls, isEmpty);
    expect(legacy.calls, ['readUrl', 'download']);
  });

  group('تصنيف أخطاء الرفع', () {
    test('مساحة التخزين خلصت = فشل دائم برسالة عربية', () {
      const error = MediaStorageFull();

      expect(MediaService.isPermanentUploadError(error), isTrue);
      expect(MediaService.permanentUploadMessage(error), contains('مساحة'));
    });

    test('الملف الكبير = فشل دائم برسالة عربية', () {
      // الحد الأعلى بقى ٢٠٠ ميجا للصور — نفس رقم السيرفر في
      // `supabase/functions/_shared/media_limits.ts` (IMAGE_MAX = 200MB)،
      // والفيديو ١٥٠ والملفات ٥٠ والصوت ٢٥ (كل نوع بحدّه في `limitFor`).
      const error = MediaTooLarge(200 * 1024 * 1024);

      expect(MediaService.isPermanentUploadError(error), isTrue);
      expect(MediaService.permanentUploadMessage(error), contains('٢٠٠'));
    });

    test('الرسالة بتقول حد نوع الملف مش أوسع سقف', () {
      // فيديو حدّه ١٥٠: الرسالة لازم تقول ١٥٠ مش ٢٠٠، وإلا المستخدم بيفضل
      // يحاول بملف أقل من الرقم اللي اتقاله.
      const video = MediaTooLarge(160 * 1024 * 1024,
          limit: VideoMedia.maxBytes);
      expect(MediaService.permanentUploadMessage(video), contains('١٥٠'));
      const doc = MediaTooLarge(60 * 1024 * 1024,
          limit: MediaService.docMaxBytes);
      expect(MediaService.permanentUploadMessage(doc), contains('٥٠'));
    });

    test('خطأ شبكة عادي مش فشل دائم', () {
      final error = Exception('SocketException: failed host lookup');

      expect(MediaService.isPermanentUploadError(error), isFalse);
    });
  });
}
