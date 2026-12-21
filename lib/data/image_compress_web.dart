import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// صورة مضغوطة من المتصفح.
class WebEncodedImage {
  const WebEncodedImage({
    required this.bytes,
    required this.mime,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final String mime;
  final int width;
  final int height;
}

/// ضغط صورة في المتصفح: تصغير + ترميز WebP على canvas.
///
/// ليه؟ على الويب مفيش `flutter_image_compress` ولا `dart:io`، فالصور كانت
/// بتترفع بحجمها الأصلي بالكامل — صورة كاميرا ٤ ميجا بتطلع على الشبكة زي
/// ما هي، وبتاخد مساحة من الباكت. المتصفح نفسه عنده الإنكودر: نرسم الصورة
/// على canvas بمقاس أصغر ونطلب منه WebP.
///
/// **الدوران:** صور الموبايل بتيجي مدوّرة بـEXIF مش ببكسلات مدوّرة، فلو
/// رسمنها زي ما هي بتطلع نايمة على جنبها. `imageOrientation: 'from-image'`
/// بيخلي المتصفح يطبّق الدوران قبل الرسم، فالنتيجة معتدلة زي ما شوفتها في
/// المعرض.
///
/// بيرجع null لو المتصفح رفض الملف أو الترميز خد وقت أطول من [timeout] —
/// المستدعي بيرفع الأصل ساعتها، والضغط ما بيمنعش الإرسال أبدًا.
Future<WebEncodedImage?> encodeImageBytes(
  Uint8List bytes, {
  required String mime,
  required int maxEdge,
  required double quality,
  Duration timeout = const Duration(seconds: 15), // design-lint: ok — مؤقت/مهلة، مش حركة
}) async { // design-lint: ok — مهلة الضغط، مش مدة حركة
  try {
    return await _encode(
      bytes,
      mime: mime,
      maxEdge: maxEdge,
      quality: quality,
    ).timeout(timeout);
  } catch (_) {
    return null;
  }
}

Future<WebEncodedImage?> _encode(
  Uint8List bytes, {
  required String mime,
  required int maxEdge,
  required double quality,
}) async {
  web.ImageBitmap? bitmap;
  try {
    final blob = web.Blob(
      <JSAny>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: mime.isEmpty ? 'application/octet-stream' : mime),
    );
    bitmap = await web.window
        .createImageBitmap(
          blob,
          web.ImageBitmapOptions(imageOrientation: 'from-image'),
        )
        .toDart;

    final width = bitmap.width;
    final height = bitmap.height;
    if (width <= 0 || height <= 0) return null;

    final longest = width > height ? width : height;
    final scale = longest > maxEdge ? maxEdge / longest : 1.0;
    final targetWidth = (width * scale).round().clamp(1, 20000);
    final targetHeight = (height * scale).round().clamp(1, 20000);

    final canvas = web.HTMLCanvasElement()
      ..width = targetWidth
      ..height = targetHeight;
    final context = canvas.getContext('2d');
    if (context is! web.CanvasRenderingContext2D) return null;
    context.drawImage(bitmap, 0, 0, targetWidth, targetHeight);

    // `toDataURL` بدل `convertToBlob`: الأخير على OffscreenCanvas مش على
    // canvas العادي، و`toDataURL` شغال في كل المتصفحات اللي بنستهدفها.
    var dataUrl = canvas.toDataURL('image/webp', quality.toJS);
    var outMime = 'image/webp';
    if (!dataUrl.startsWith('data:image/webp')) {
      // متصفح مش بيدعم ترميز WebP (Safari القديم): JPEG بدل PNG كبير.
      dataUrl = canvas.toDataURL('image/jpeg', quality.toJS);
      outMime = 'image/jpeg';
    }
    final comma = dataUrl.indexOf(',');
    if (comma < 0) return null;
    final data = base64Decode(dataUrl.substring(comma + 1));
    if (data.isEmpty) return null;
    return WebEncodedImage(
      bytes: data,
      mime: outMime,
      width: targetWidth,
      height: targetHeight,
    );
  } catch (_) {
    return null;
  } finally {
    bitmap?.close();
  }
}
