import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/image_cache_budget.dart';

/// ميزانية كاش الصور: على جهاز ٢ جيجا الكاش الافتراضي (١٠٠ ميجا) أكبر من
/// نص هيب التطبيق، فبيخلص بـOOM مع أول صور كبيرة.
void main() {
  test('سقف الكاش بيتحدد من رام الجهاز', () {
    expect(imageCacheBytesFor(1024), 32 * 1024 * 1024);
    expect(imageCacheBytesFor(2048), 32 * 1024 * 1024);
    expect(imageCacheBytesFor(3072), 48 * 1024 * 1024);
    expect(imageCacheBytesFor(4096), 64 * 1024 * 1024);
    expect(imageCacheBytesFor(8192), 100 * 1024 * 1024);
    expect(imageCacheBytesFor(null), 48 * 1024 * 1024);
  });

  test('جهاز ٢ جيجا: الميزانية أقل من نص الهيب المتاح (~١٩٢ ميجا)', () {
    expect(imageCacheBytesFor(2048), lessThan(96 * 1024 * 1024));
  });

  test('عدد الصور في الكاش في حدود معقولة', () {
    for (final mb in <int>[32, 48, 64, 100]) {
      final n = imageCacheCountFor(mb * 1024 * 1024);
      expect(n, greaterThanOrEqualTo(80));
      expect(n, lessThanOrEqualTo(400));
    }
  });
}
