import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// كاش المتصفح على الويب: نفس الكاش اللي web/sw.js بيملاه.
///
/// الكاش اسمه `rasael-<رقم البناء>` (شوف web/sw.js)، والاسم ده هو اللي
/// بيميّز كاشنا عن أي كاش تاني على نفس الأصل — فبنجمع ونمسح اللي بالاسم
/// ده بس. مسح كاش حد تاني على نفس الأصل غلط.
const String _prefix = 'rasael-';

/// حجم كل المدخلات المتخزنة بالبايت.
///
/// الرقم ده هو اللي المستخدم بيشوفه في «كاش الصور والفويس». قبل كده كان
/// بيقيس كاش الميديا على القرص بس — والويب مفيهوش قرص، فالرقم كان بيطلع
/// صفر والكاش الحقيقي (ملفات التطبيق والصور اللي الـSW خزّنها) مش محسوب.
Future<int> sizeBytes() async {
  try {
    final storage = web.window.caches;
    final names = (await storage.keys().toDart).toDart;
    var total = 0;
    for (final name in names) {
      final cacheName = name.toDart;
      if (!cacheName.startsWith(_prefix)) continue;
      total += await _cacheBytes(await storage.open(cacheName).toDart);
    }
    return total;
  } catch (_) {
    // المتصفح مش بيدعم Cache Storage (أو الوضع الخاص بيمنعه): صفر.
    return 0;
  }
}

Future<int> _cacheBytes(web.Cache cache) async {
  var total = 0;
  final requests = (await cache.keys().toDart).toDart;
  for (final request in requests) {
    try {
      final response = await cache.match(request).toDart;
      if (response == null) continue;
      total += await _responseBytes(response);
    } catch (_) {
      // مدخل واحد بايظ ما يوقفش الحساب كله
      continue;
    }
  }
  return total;
}

/// حجم الرد: الـ`content-length` اللي السيرفر بعته لو موجود.
///
/// بنقراه من الهيدر قبل ما نجرّب نقرا الجسم: قراية كل الردود في الذاكرة
/// (باندل 10 ميجا + محرك 5 ميجا) على شاشة الإعدادات مش مقبولة. لو الهيدر
/// مش موجود (نادر: كل الردود المتكاشة `ok` من سيرفر عادي) بنقرا الجسم.
Future<int> _responseBytes(web.Response response) async {
  final header = response.headers.get('content-length');
  final declared = header == null ? null : int.tryParse(header);
  if (declared != null) return declared;
  try {
    return (await response.blob().toDart).size;
  } catch (_) {
    return 0;
  }
}

/// مسح كاش الـservice worker كله (كل بناء، مش البناء الحالي بس).
Future<void> clear() async {
  try {
    final storage = web.window.caches;
    final names = (await storage.keys().toDart).toDart;
    for (final name in names) {
      final cacheName = name.toDart;
      if (!cacheName.startsWith(_prefix)) continue;
      await storage.delete(cacheName).toDart;
    }
  } catch (_) {
    // مفيش حاجة تتشال
  }
}
