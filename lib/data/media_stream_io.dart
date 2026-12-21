import 'dart:convert';
import 'dart:io';

/// رفع ملف من القرص بالبث — أندرويد/آيفون/سطح المكتب.
///
/// الملفات الكبيرة (فيديو لحد ١٥٠ ميجا) مينفعش تتحمّل في الذاكرة كلها،
/// فالجسم بيتبعت كـstream. بيرمي [MediaPutRejected] لو الحالة مش 2xx،
/// والمستدعي هو اللي بيحوّل الحالة لخطأ مفهوم للمستخدم.
class MediaPutRejected implements Exception {
  const MediaPutRejected(this.status, this.body);

  final int status;
  final String body;
}

Future<void> putFileStream({
  required Uri url,
  required Map<String, String> headers,
  required int size,
  required Stream<List<int>> body,
}) async {
  final client = HttpClient();
  try {
    final request = await client.putUrl(url);
    headers.forEach(request.headers.set);
    request.headers.contentLength = size;
    await request.addStream(body);
    final response = await request.close();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var text = '';
      try {
        text = await response
            .transform(const Utf8Decoder(allowMalformed: true))
            .join();
      } catch (_) {
        // جسم مش مقروء: بنكمّل بالحالة بس.
      }
      throw MediaPutRejected(response.statusCode, text);
    }
    await response.drain<void>();
  } finally {
    client.close();
  }
}
