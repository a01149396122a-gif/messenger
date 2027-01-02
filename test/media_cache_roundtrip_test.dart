import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/data/media_storage.dart';

/// تخزين مزيّف: بيرجّع بايتات ثابتة، أو يفشل بسبب محدد.
class _FakeStorage implements MediaStorage {
  _FakeStorage({this.bytes, this.failure});

  List<int>? bytes;
  MediaReadFailure? failure;
  int downloads = 0;

  @override
  Future<List<int>?> download(String path) async {
    downloads++;
    final error = failure;
    if (error != null) throw error;
    return bytes;
  }

  @override
  Future<MediaUrl?> readUrl(String path) async {
    final error = failure;
    if (error != null) throw error;
    return MediaUrl(
      url: 'https://example.test/$path',
      provider: 'fake',
      expiresAt: DateTime.now().add(const Duration(minutes: 15)), // design-lint: ok (صلاحية لينك، مش حركة)
    );
  }

  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required dynamic media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  }) async =>
      throw UnimplementedError();

  @override
  Future<void> delete(String path) async {}

  /// الطبقة دي مش بتكاش لينكات، فمفيش حاجة تتشال. (الواجهة بقت بتسأل
  /// الطبقة تنسى لينك محفوظ لما يرجع ٤٠٣ — الفيك ده مش بيكاش.)
  @override
  Future<void> forgetSignedUrl(String path) async {}

}

void main() {
  late Directory dir;
  late _FakeStorage storage;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('media_cache_test');
    storage = _FakeStorage(bytes: <int>[1, 2, 3, 4]);
    MediaCache.debugDir = dir;
    MediaCache.debugStorage = storage;
  });

  tearDown(() async {
    MediaCache.debugDir = null;
    MediaCache.debugStorage = null;
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('التنزيل بيتكتب بنفس المفتاح اللي البحث بيدوّر بيه', () async {
    const path = 'chat/c1/u1/photo.jpg';

    final first = await MediaCache.instance.get(path);
    expect(first, isNotNull, reason: 'التنزيل الأول لازم ينجح');
    expect(storage.downloads, 1);

    // الحالة اللي كانت بتكسر: الملف اتكتب بمفتاح «chat-media|path» والبحث
    // بيدوّر بمفتاح «path»، فالكاش ماكانش بيصيب أبدًا.
    final cached = await MediaCache.instance.lookup(path);
    expect(cached, isNotNull, reason: 'الملف اللي اتنزّل لازم يتلاقى في الكاش');

    final second = await MediaCache.instance.get(path);
    expect(second, isNotNull);
    expect(storage.downloads, 1, reason: 'ممنوع تنزيل تاني لنفس المسار');
  });

  test('صورة رفعت من الجهاز بتتعرض من غير أي شبكة', () async {
    const path = 'chat/c1/u1/mine.jpg';
    final source = File('${dir.path}/source.jpg')
      ..writeAsBytesSync(<int>[9, 8, 7, 6, 5]);

    final stored = await MediaCache.instance.put(path, source);
    expect(stored, isNotNull);

    // مفيش شبكة خالص: لو حاول ينزّل، العدّاد هيزيد.
    final shown = await MediaCache.instance.lookup(path);
    expect(shown, isNotNull, reason: 'الملف المحلي لازم يتلاقى بنفس المسار');
    expect(shown!.readAsBytesSync(), source.readAsBytesSync());
    expect(storage.downloads, 0);
  });

  test('put ثم lookup ثم get ثم getStreamed — نفس الملف من غير شبكة', () async {
    const path = 'chat/c1/u1/one.jpg';
    final source = File('${dir.path}/one.jpg')
      ..writeAsBytesSync(<int>[4, 3, 2, 1]);

    expect(await MediaCache.instance.put(path, source), isNotNull);

    // أي نداء شبكة بعد كده بيفشل: الملف لازم يتلاقى من القرص بس.
    storage.failure = const MediaReadFailure('must_not_download');

    expect(await MediaCache.instance.lookup(path), isNotNull);
    expect(await MediaCache.instance.get(path), isNotNull);
    expect(await MediaCache.instance.getStreamed(path), isNotNull);
    expect(storage.downloads, 0, reason: 'ممنوع أي تنزيل بعد put');
  });

  test('كاشات الرام بتتمسح مع كاش القرص', () async {
    var cleared = 0;
    MediaCache.registerMemoryCache(() => cleared++);
    await MediaCache.instance.clear();
    expect(cleared, 1, reason: 'كل كاش في الرام بيتمسح مع الكاش');
  });

  test('فشل القراءة بيسجّل السبب بدل ما يسكت', () async {
    const path = 'chat/c1/u1/broken.jpg';
    storage.failure = const MediaReadFailure('read_url_500_slot_lookup_failed');

    final result = await MediaCache.instance.get(path);
    expect(result, isNull);
    expect(
      MediaCache.instance.lastFailureFor(path),
      'read_url_500_slot_lookup_failed',
      reason: 'الشاشة بتعرض السبب وبتسجّله',
    );
  });
}
