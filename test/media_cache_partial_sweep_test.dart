// الأجزاء الناقصة (.part) بتنزّل بايتات على القرص: بتتعد في حجم الكاش
// وبتتنضّف من المسح الدوري بعد ٧ أيام، زي ما التنزيل بيتخلى عنها.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    dir = await Directory.systemTemp.createTemp('media_cache_parts');
    MediaCache.debugDir = dir;
  });

  tearDown(() async {
    MediaCache.debugDir = null;
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('المسح الدوري بيشيل الجزء القديم وبيسيب الجديد والملفات الكاملة',
      () async {
    final File stale = File('${dir.path}/old.bin.part');
    await stale.writeAsBytes(List<int>.filled(1000, 1));
    await stale.setLastModified(
      DateTime.now().subtract(const Duration(days: 8)),
    );
    final File fresh = File('${dir.path}/fresh.bin.part');
    await fresh.writeAsBytes(List<int>.filled(1000, 1));
    final File done = File('${dir.path}/done.bin');
    await done.writeAsBytes(List<int>.filled(1000, 1));

    await MediaCache.instance.sweepNow();

    expect(await stale.exists(), isFalse,
        reason: 'تنزيل اتساب ٨ أيام مش هيكمّل — بيتشال');
    expect(await fresh.exists(), isTrue,
        reason: 'الجزء اللي لسه في مدة الاستكمال بيفضل');
    expect(await done.exists(), isTrue,
        reason: 'الملفات الكاملة مالهاش علاقة بالمسح ده');
  });

  test('حجم الكاش بيعد الأجزاء الناقصة', () async {
    await File('${dir.path}/half.bin.part')
        .writeAsBytes(List<int>.filled(4096, 7));

    expect(await MediaCache.instance.sizeBytes(), greaterThanOrEqualTo(4096),
        reason: 'البايتات النازلة على القرص بتتحسب في الحجم المعروض');
  });
}
