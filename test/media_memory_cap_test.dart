import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/perf/image_cache_budget.dart';
import 'package:messenger/data/media_cache.dart';

/// كاش الرام لازم يكون مسقوف: من غير سقف، خريطة «الملفات الموجودة» في
/// MediaCache بتكبر مع كل صورة في كل شات لحد ما التطبيق يتقفل.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('سقف كاش صور فلاتر في الرام = ٤٠ ميجا / ٢٠٠ صورة', () {
    final ImageCache cache = PaintingBinding.instance.imageCache;
    expect(cache.maximumSizeBytes, 100 << 20, reason: 'الافتراضي قبل التطبيق');
    applyImageCacheBudget(PaintingBinding.instance);
    expect(cache.maximumSizeBytes, kImageCacheMaxBytes);
    expect(cache.maximumSizeBytes, 40 << 20);
    expect(cache.maximumSize, kImageCacheMaxEntries);
  });

  test('خريطة «موجود على القرص» بتتسقف وبتطرد الأقدم', () async {
    final Directory dir = await Directory.systemTemp.createTemp('media_cap');
    MediaCache.debugDir = dir;
    addTearDown(() async {
      MediaCache.debugDir = null;
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });

    final List<int> bytes = <int>[1, 2, 3, 4];
    const int total = MediaCache.maxPresentEntries + 250;
    for (var i = 0; i < total; i++) {
      final String path = 'chat/u1/cap$i.jpg';
      await File('${dir.path}/${MediaCache.storageKeyFor(path, null)}.bin')
          .writeAsBytes(bytes);
      expect(await MediaCache.instance.lookup(path), isNotNull);
      expect(
        MediaCache.instance.debugPresentCount,
        lessThanOrEqualTo(MediaCache.maxPresentEntries),
        reason: 'الخريطة عدّت السقف عند $i',
      );
    }
    // الأقدم اتطرد: بيرجع للقرص (نفس الملف موجود، مش تنزيل) بدل ما يفضل
    // في الرام للأبد.
    expect(MediaCache.instance.debugPresentCount,
        MediaCache.maxPresentEntries);
    final File? oldest = await MediaCache.instance.lookup('chat/u1/cap0.jpg');
    expect(oldest, isNotNull);
  });
}
