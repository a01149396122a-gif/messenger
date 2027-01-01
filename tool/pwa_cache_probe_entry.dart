import 'dart:js_interop';

import 'package:messenger/data/browser_cache_web.dart' as browser_cache;

/// مدخل صغير بيتصرّف لـJavaScript وقت القياس بس (tool/pwa_cache_probe.mjs).
///
/// الغرض: نشغّل **نفس** الكود اللي زر المسح بيندا عليه (`browser_cache_web.dart`)
/// جوه متصفح حقيقي، بدل ما نعيد كتابة نفس المنطق في السكربت ونقيس نسخة
/// تانية غير اللي بتتشحن. مش جزء من التطبيق ومش بيتنشر.
@JS('rasaelCacheBytes')
external set _cacheBytes(JSFunction fn);

@JS('rasaelCacheClear')
external set _cacheClear(JSFunction fn);

void main() {
  _cacheBytes = (() async => (await browser_cache.sizeBytes()).toJS).toJS;
  _cacheClear = (() async {
    await browser_cache.clear();
  }).toJS;
}
