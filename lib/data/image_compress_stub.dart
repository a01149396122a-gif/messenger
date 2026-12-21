import 'dart:typed_data';

/// نسخة غير المتصفح: مفيش ترميز صور في Dart نفسه.
///
/// على الموبايل الترميز بيمشي على إنكودر النظام في
/// `flutter_image_compress` (انظر `image_compressor.dart`)، والملف ده
/// بيتحمّل بس لما يكون التطبيق على الويب. بيرجع null دايمًا عشان
/// المستدعي يعرف إنه يرفع الأصل.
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

Future<WebEncodedImage?> encodeImageBytes(
  Uint8List bytes, {
  required String mime,
  required int maxEdge,
  required double quality,
  Duration timeout = const Duration(seconds: 15), // design-lint: ok — مؤقت/مهلة، مش حركة
}) async => // design-lint: ok — مهلة الضغط، مش مدة حركة
    null;
