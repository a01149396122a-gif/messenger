import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// سقف الكاش (`cacheMaxMb`) مش إعداد ديكوري: بيحدد الحجم الفعلي على القرص.
///
/// العيب اللي كان بيتقال عليه «مفيش مستهلك»: القيمة دي هي اللي
/// `MediaCache.maxBytes` بيرجّعها، والتنظيف بيقارن بيها. التست ده بيثبت
/// إن تغييرها بيغيّر السقف الحقيقي والملفات اللي بتتشال.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AppSettingsStore.instance.load();
    dir = await Directory.systemTemp.createTemp('media_cache_cap');
    MediaCache.debugDir = dir;
  });

  tearDown(() async {
    MediaCache.debugDir = null;
    await AppSettingsStore.instance.setCacheMaxMb(
        AppSettingsStore.defaultCacheMaxMb);
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  int totalBytes() => dir
      .listSync(recursive: true)
      .whereType<File>()
      .fold<int>(0, (int sum, File f) => sum + f.lengthSync());

  Future<File> blob(int index, int bytes) async {
    final File source = File('${dir.path}/src_$index.bin');
    await source.writeAsBytes(List<int>.filled(bytes, 65 + index));
    return source;
  }

  test('تغيير السقف بيغيّر MediaCache.maxBytes وسقف التنظيف', () async {
    // أقل سقف مسموح ٥٠ ميجا (clampCacheMb).
    await AppSettingsStore.instance.setCacheMaxMb(50);
    expect(MediaCache.maxBytes, 50 * 1024 * 1024);
    expect(MediaCache.trimToBytes, (50 * 1024 * 1024 * 0.8).round());

    await AppSettingsStore.instance.setCacheMaxMb(80);
    expect(MediaCache.maxBytes, 80 * 1024 * 1024,
        reason: 'الكاش بيقرا القيمة الجديدة على طول');
    expect(MediaCache.trimToBytes, (80 * 1024 * 1024 * 0.8).round());
  });

  test('أقل سقف (٥٠ ميجا) بيشيل ملفات فعلًا (مش ٢٥٠ الافتراضي)', () async {
    await AppSettingsStore.instance.setCacheMaxMb(AppSettingsStore.minCacheMaxMb);
    const int chunk = 20 * 1024 * 1024; // ٢٠ م.ب لكل ملف

    for (int i = 0; i < 3; i++) {
      final File source = await blob(i, chunk);
      await MediaCache.instance.put('chat-1/u/m$i.webp', source);
      // التنظيف بيشتغل بعد الكتابة من غير await.
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    // وقت إضافي لآخر دورة تنظيف.
    for (int i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    final int total = totalBytes();
    expect(total, lessThanOrEqualTo(MediaCache.maxBytes),
        reason: 'الحجم على القرص لازم يفضل تحت السقف المضبوط من الإعدادات');
    expect(total, lessThan(3 * chunk),
        reason: 'لو السقف مابيتنفذش، التلات ملفات (٦٠ م.ب) هيفضلوا');
  });
}
