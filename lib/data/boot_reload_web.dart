import 'package:web/web.dart' as web;

import 'browser_cache.dart' as browser_cache;

/// مسح كاش الـservice worker ثم إعادة تحميل الصفحة من الشبكة.
///
/// بترجّع `true` لما تكون عملت إعادة تحميل فعلية: اللي بادىء الدالة لازم
/// ما يكمّلش أي شغل بعدها لأن الصفحة بتبدأ من الأول.
Future<bool> cleanBootReload() async {
  try {
    await browser_cache.clear();
  } catch (_) {
    // الكاش مش متاح (وضع خاص/متصفح قديم): بنعيد التحميل برضه، ده أحسن
    // من إننا نسيب المستخدم على شاشة معلّقة.
  }
  try {
    web.window.location.reload();
    return true;
  } catch (_) {
    // مفيش إعادة تحميل ممكنة: اللي بادىء الدالة بيكمّل بالطريقة العادية.
    return false;
  }
}
