/// نسخة الويب من رفع الملفات بالبث.
///
/// المتصفح مابيقراش ملف من القرص، والرفع هناك بيمشي على `media.bytes` جوه
/// `B2MediaStorage.upload`، فالمسار ده مش بيتنفّذ أصلًا. الملف موجود عشان
/// `dart:io` مايتستوردش في بناء الويب.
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
  throw UnsupportedError('putFileStream is not available on the web');
}
