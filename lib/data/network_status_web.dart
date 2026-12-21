import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// نسخة المتصفح: `navigator.onLine` + أحداث `online`/`offline`.
///
/// دي الحاجة الوحيدة اللي بتقول لنا فورًا إن النت رجع. من غيرها الرسالة
/// المستنية كانت بتفضل في الطابور لحد ما حد يفتح الشات تاني.
void start(void Function(bool online) onChange) {
  onChange(web.window.navigator.onLine);
  web.window.addEventListener(
    'online',
    ((web.Event _) => onChange(true)).toJS,
  );
  web.window.addEventListener(
    'offline',
    ((web.Event _) => onChange(false)).toJS,
  );
}
