import 'dart:async';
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
/// هو `flt-platform-view-slot` اللي المحرك بيحرّكه. ولو العنصر لسه مش متزرّع
/// (مفيش assignedSlot)، بنطلع في شجرة الـDOM لحد ما نلاقي الـslot.
///
/// بيتنادى كذا مرة بعد الرسم لأن العنصر ممكن يتزرّع بعد أول إطار.
void pinPlatformViewSlot() {
  _pin();
  Future<void>.delayed(const Duration(milliseconds: 150), _pin); // design-lint: ok (مؤقت أو مهلة، مش حركة)
  Future<void>.delayed(const Duration(milliseconds: 500), _pin); // design-lint: ok (مؤقت أو مهلة، مش حركة)
}

/// كتم + playsInline على عنصر الفيديو قبل `play()`: من غيرهم المتصفح
/// بيرفض التشغيل التلقائي بصوت، والفيديو بيقف من غير ما المستخدم يفهم ليه.
void prepareVideoElementForAutoplay() {
  try {
    final list = _querySelectorAll('video');
    final length = list.getProperty<JSNumber?>('length'.toJS)?.toDartInt ?? 0;
    for (var i = 0; i < length; i++) {
      final video = list.callMethod<JSObject?>('item'.toJS, i.toJS);
      if (video == null) continue;
      video.setProperty('muted'.toJS, true.toJS);
      video.setProperty('playsInline'.toJS, true.toJS);
    }
  } catch (_) {
    // مش حرج: أسوأ حالة إن التشغيل التلقائي يترفض ونعرض زر تشغيل.
  }
}

void _pin() {
  try {
    final list = _querySelectorAll('video');
    final length = list.getProperty<JSNumber?>('length'.toJS)?.toDartInt ?? 0;
    for (var i = 0; i < length; i++) {
      final video = list.callMethod<JSObject?>('item'.toJS, i.toJS);
      if (video == null) continue;
      // ١) العنصر نفسه يخرج من تخطيط الصفحة: في الـlight DOM جوه
      // flt-glass-pane، وعرضه (٨٧٢ في معاينة الحالة) بيوسّع body لـ٢٥٦٠ في
      // شاشة ١٢٨٠ — وده اللي بيزح طبقة اللمس عن الرسم.
      final videoStyle = video.getProperty<JSObject?>('style'.toJS);
      videoStyle?.setProperty('position'.toJS, 'absolute'.toJS);
      videoStyle?.setProperty('left'.toJS, '0px'.toJS);
      videoStyle?.setProperty('top'.toJS, '0px'.toJS);
      // الصورة تتحط جوه المساحة كاملة من غير قص (الشاشة الكاملة بتدي
      // العنصر مساحة أكبر من نسبة الفيديو).
      videoStyle?.setProperty('object-fit'.toJS, 'contain'.toJS);

      // ٢) والـslot اللي المحرك بيحرّكه يتثبّت على أصل حاويته.
      final wrapper = _slotOf(video);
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

/// بيدوّر على `flt-platform-view-slot` اللي بيحتوي العنصر.
JSObject? _slotOf(JSObject video) {
  try {
    final slot = video.getProperty<JSObject?>('assignedSlot'.toJS);
    final direct = slot?.getProperty<JSObject?>('parentElement'.toJS);
    if (direct != null) return direct;
    JSObject? node = video.getProperty<JSObject?>('parentElement'.toJS);
    for (var i = 0; i < 8 && node != null; i++) {
      final tag = node.getProperty<JSString?>('tagName'.toJS)?.toDart;
      if (tag == 'FLT-PLATFORM-VIEW-SLOT') return node;
      node = node.getProperty<JSObject?>('parentElement'.toJS);
    }
    return null;
  } catch (_) {
    return null;
  }
}
