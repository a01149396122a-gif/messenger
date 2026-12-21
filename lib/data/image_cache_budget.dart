import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// ميزانية كاش الصور في الذاكرة.
///
/// Flutter الافتراضي ١٠٠٠ صورة / ١٠٠ ميجا. على جهاز ٢ جيجا رام، هيب
/// التطبيق عادةً حوالي ١٩٢ ميجا — يعني الكاش لوحده ممكن ياكل نص المتاح
/// ويخلّي أي صورة كبيرة بعدها OOM. الرقم هنا بيتحدد من رام الجهاز.
///
/// الملف ده بيانات/كاش بس: مفيش أي تغيير في شكل أو حركة.

/// سقف البايتات حسب رام الجهاز (بالميجابايت). null = الرام مش معروف.
int imageCacheBytesFor(int? ramMb) {
  if (ramMb == null) return 48 * 1024 * 1024;
  if (ramMb <= 2048) return 32 * 1024 * 1024;
  if (ramMb <= 3072) return 48 * 1024 * 1024;
  if (ramMb <= 4096) return 64 * 1024 * 1024;
  return 100 * 1024 * 1024;
}

/// عدد الصور المسموح في الكاش. متوسط صورة فقاعة ~0.3 ميجا، فالسقف
/// الحقيقي هو البايتات؛ الرقم ده بس بيمنع آلاف الصور الصغيرة من التكدس.
int imageCacheCountFor(int bytes) {
  final n = (bytes / (256 * 1024)).round();
  if (n < 80) return 80;
  if (n > 400) return 400;
  return n;
}

/// إجمالي الرام من /proc/meminfo (أندرويد ولينكس). null لو مش متاح.
Future<int?> deviceRamMb() async {
  if (!Platform.isAndroid && !Platform.isLinux) return null;
  try {
    final lines = await File('/proc/meminfo').readAsLines();
    for (final line in lines) {
      if (!line.startsWith('MemTotal:')) continue;
      final digits = line.replaceAll(RegExp(r'[^0-9]'), '');
      final kb = int.tryParse(digits);
      if (kb == null || kb <= 0) return null;
      return (kb / 1024).round();
    }
  } catch (e) {
    debugPrint('image cache budget: مش قادر أقرا الرام ($e)');
  }
  return null;
}

/// بيطبّق الميزانية على كاش Flutter. آمن يتنادى أكتر من مرة.
void configureImageCacheBudget({int? ramMb}) {
  final bytes = imageCacheBytesFor(ramMb);
  final cache = PaintingBinding.instance.imageCache;
  cache.maximumSizeBytes = bytes;
  cache.maximumSize = imageCacheCountFor(bytes);
  if (kDebugMode || const bool.fromEnvironment('PERF_TRACE')) {
    debugPrint('[perf] image_cache: ram=${ramMb ?? '?'}MB budget=${bytes ~/ (1024 * 1024)}MB');
  }
}

/// بيتنادى من main بعد ensureInitialized: بيقرا الرام ويظبط الكاش.
Future<void> initImageCacheBudget() async {
  final ram = await deviceRamMb();
  configureImageCacheBudget(ramMb: ram);
}
