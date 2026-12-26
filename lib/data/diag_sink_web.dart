import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// مؤقت: بيخزّن سطور التشخيص في localStorage عشان تتقرا بعدين
/// حتى لو الـconsole اتقفل أو الصفحة اتعملها reload.
void diagSink(String line) {
  try {
    final String? prev = web.window.localStorage.getItem('TICKDIAG');
    final String next = (prev == null || prev.isEmpty) ? line : '$prev\n$line';
    web.window.localStorage.setItem(
      'TICKDIAG',
      next.length > 60000 ? next.substring(next.length - 60000) : next,
    );
  } catch (_) {
    // التشخيص ما يكسرش التطبيق
  }
}
