import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// على الويب الصفحة بتتمسح مع أي reload/navigation من غير `paused`،
/// والقياسات المعلّقة في الذاكرة بتضيع معاها. الهوك ده بيفلّش قبل ما
/// الصفحة تروح.
///
/// `addEventListener` بياخد `EventListener` وهو `JSFunction`، فالأغلفة
/// لازم تتحوّل بـ`.toJS` — closure دارت عادي مش JSFunction.
void installPerfFlushHook(void Function() onFlush) {
  final web.EventListener onPageHide = ((web.Event _) => onFlush()).toJS;
  final web.EventListener onVisibility =
      ((web.Event _) {
        if (web.document.visibilityState == 'hidden') onFlush();
      }).toJS;
  web.window.addEventListener('pagehide', onPageHide);
  web.document.addEventListener('visibilitychange', onVisibility);
}
