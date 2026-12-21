import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// أول عنصر فيديو في الصفحة.
@JS('document.querySelector')
external JSObject? _querySelector(String selector);

/// بيثبّت الـslot بتاع عنصر الفيديو على أصل حاويته.
///
/// ليه؟ المحرك بيحط الـslot بـ`position: absolute` + `transform: translate(x,y)`
/// **من غير** `left/top` (شوف _engine/engine/platform_views/embedder.dart →
/// _resetAnchor). يعني نقطة الأصل هي "الموضع الطبيعي" للعنصر جوه أبوه، والموضع
/// ده في RTL بيبدأ من الحافة اليمين — فالعنصر بيتحط معكوس/مزحلق. CSS من
/// الصفحة مش بيوصل للـslot لأنه جوه shadow root بتاع `flt-glass-pane`، فبنوصله
/// من عنصر الفيديو نفسه: `assignedSlot` هو الـ`<slot>` اللي بيعرضه، وأبوه هو
/// `flt-platform-view-slot` اللي المحرك بيحرّكه.
void pinPlatformViewSlot() {
  try {
    final video = _querySelector('video');
    if (video == null) return;
    final slot = video.getProperty<JSObject?>('assignedSlot'.toJS);
    final wrapper = slot?.getProperty<JSObject?>('parentElement'.toJS);
    if (wrapper == null) return;
    final style = wrapper.getProperty<JSObject?>('style'.toJS);
    if (style == null) return;
    style.setProperty('left'.toJS, '0px'.toJS);
    style.setProperty('top'.toJS, '0px'.toJS);
    style.setProperty('direction'.toJS, 'ltr'.toJS);
  } catch (_) {
    // مش حرج: أسوأ حالة إن العنصر يفضل في مكانه القديم.
  }
}
