import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

/// الويب: تنزيل الصورة.
///
/// `a.download` بيتجاهله المتصفح للينكات اللي على أصل تاني (لينك Supabase
/// الموقّع)، والضغط كان بيعمل تنقّل والعارض بيتقفل من غير ما ينزل حاجة.
/// الحل: بنجيب البايتس ونعمل `blob:` URL على نفس الأصل — ده بيتحمّل فعلًا.
Future<bool> saveMediaToDevice({
  required String? url,
  required String? filePath,
  required String fileName,
}) async {
  if (url == null || url.isEmpty) return false;
  try {
    final response = await http.get(Uri.parse(url));
    if (response.statusCode < 200 || response.statusCode >= 300) return false;
    final blob = web.Blob(
      <JSAny>[response.bodyBytes.toJS].toJS,
      web.BlobPropertyBag(type: 'application/octet-stream'),
    );
    final objectUrl = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = objectUrl
      ..download = fileName
      ..style.display = 'none';
    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(objectUrl);
    return true;
  } catch (_) {
    return false;
  }
}

/// الويب: `navigator.share` لو المتصفح بيدعمه، وإلا false عشان الزرار
/// يختفي بدل ما يبقى ميّت.
Future<bool> shareMedia({
  required String? url,
  required String? filePath,
  required String fileName,
  String? text,
}) async {
  final navigator = web.window.navigator;
  if (!navigator.has('share')) return false;
  try {
    final data = <String, String>{
      if (url != null && url.isNotEmpty) 'url': url,
      if (text != null && text.isNotEmpty) 'text': text,
    }.jsify();
    final result = navigator.callMethod<JSAny?>('share'.toJS, data);
    if (result.isA<JSPromise>()) {
      await (result as JSPromise).toDart;
    }
    return true;
  } catch (error) {
    // إلغاء المستخدم (AbortError) مش فشل. أي حاجة تانية — المتصفح رفض
    // المشاركة — فشل حقيقي، ولازم يبان للمستخدم بدل ما الشاشة تسكت.
    return error.toString().contains('AbortError');
  }
}

/// الويب: مشاركة نص/لينك عبر `navigator.share`، بنفس قاعدة `shareMedia`.
Future<bool> shareText(String text) async {
  final navigator = web.window.navigator;
  if (!navigator.has('share')) return false;
  final body = text.trim();
  if (body.isEmpty) return false;
  try {
    final data = <String, String>{'text': body}.jsify();
    final result = navigator.callMethod<JSAny?>('share'.toJS, data);
    if (result.isA<JSPromise>()) {
      await (result as JSPromise).toDart;
    }
    return true;
  } catch (error) {
    return error.toString().contains('AbortError');
  }
}
