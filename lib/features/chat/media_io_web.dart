import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('navigator')
external JSObject get _navigator;

/// الويب: تنزيل الملف من لينك موقّع بـ`download` attr.
Future<bool> saveMediaToDevice({
  required String? url,
  required String? filePath,
  required String fileName,
}) async {
  if (url == null || url.isEmpty) return false;
  final anchor = html.AnchorElement(href: url)
    ..download = fileName
    ..style.display = 'none';
  html.document.body?.children.add(anchor);
  anchor.click();
  anchor.remove();
  return true;
}

/// الويب: `navigator.share` لو المتصفح بيدعمه، وإلا false عشان الزرار
/// يختفي بدل ما يبقى ميّت.
Future<bool> shareMedia({
  required String? url,
  required String? filePath,
  required String fileName,
  String? text,
}) async {
  final hasShare = _navigator.has('share');
  if (!hasShare) return false;
  try {
    final data = <String, String>{
      if (url != null && url.isNotEmpty) 'url': url,
      if (text != null && text.isNotEmpty) 'text': text,
    }.jsify();
    final result = _navigator.callMethodVarArgs<JSAny?>('share'.toJS, <JSAny?>[data as JSAny]);
    if (result is JSPromise) await result.toDart;
    return true;
  } catch (_) {
    // المستخدم قفل قايمة المشاركة — مش خطأ.
    return true;
  }
}
