import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// قياس الكيبورد على الويب.
///
/// المتصفح مابيعطيش ارتفاع الكيبورد؛ اللي بيحصل إن `visualViewport` بيصغّر
/// لما الكيبورد يفتح. فالمسافة المغطاة = `innerHeight - visualViewport.height
/// - visualViewport.offsetTop`. بنقراها عند كل `resize`/`scroll` على
/// الـvisual viewport، وكمان على `window.resize` احتياطًا.
void startWatch(void Function(double inset) onChanged) {
  double read() {
    final web.VisualViewport? viewport = web.window.visualViewport;
    if (viewport == null) return 0;
    final double hidden = web.window.innerHeight.toDouble() -
        viewport.height.toDouble() -
        viewport.offsetTop.toDouble();
    return hidden > 0 ? hidden : 0;
  }

  void update() => onChanged(read());

  void handle(web.Event _) => update();

  final JSFunction listener = handle.toJS;
  web.window.visualViewport?.addEventListener('resize', listener);
  web.window.visualViewport?.addEventListener('scroll', listener);
  web.window.addEventListener('resize', listener);
  update();
}
