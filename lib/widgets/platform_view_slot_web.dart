import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// كل عناصر الفيديو في الصفحة.
@JS('document.querySelectorAll')
external JSObject _querySelectorAll(String selector);

/// بيثبّت الـslot بتاع كل عنصر فيديو على أصل حاويته.
///
/// ليه؟ المحرك بيحط الـslot بـ`position: absolute` + `transform: translate(x,y)`
/// **من غير** `left/top` (شوف _engine/engine/platform_views/embedder.dart →
/// _resetAnchor). يعني نقطة الأصل هي "الموضع الطبيعي" للعنصر جوه أبوه، والموضع
/// ده في RTL بيبدأ من الحافة اليمين — فالعنصر بيتحط معكوس/مزحلق، مهما كان
/// اتجاه الودجت اللي حواليه.
///
/// CSS من الصفحة مش بيوصل للـslot لأنه جوه shadow root بتاع `flt-glass-pane`،
/// فبنوصله من العنصر نفسه: `assignedSlot` هو الـ`<slot>` اللي بيعرضه، وأبوه
/// هو `flt-platform-view-slot` اللي المحرك بيحرّكه. بنلف على كل عناصر الفيديو
/// (ممكن يكون فيه أكتر من واحد في الصفحة: فقاعة شات + معاينة محرر).
void pinPlatformViewSlot() {
  try {
    final list = _querySelectorAll('video');
    final length = list.getProperty<JSNumber?>('length'.toJS)?.toDartInt ?? 0;
    for (var i = 0; i < length; i++) {
      final video = list.callMethod<JSObject?>('item'.toJS, i.toJS);
      if (video == null) continue;
      final slot = video.getProperty<JSObject?>('assignedSlot'.toJS);
      final wrapper = slot?.getProperty<JSObject?>('parentElement'.toJS);
      if (wrapper == null) continue;
      final style = wrapper.getProperty<JSObject?>('style'.toJS);
      if (style == null) continue;
      style.setProperty('left'.toJS, '0px'.toJS);
      style.setProperty('top'.toJS, '0px'.toJS);
      style.setProperty('direction'.toJS, 'ltr'.toJS);
    }
  } catch (_) {
    // مش حرج: أسوأ حالة إن العنصر يفضل في مكانه القديم.
  }
}
