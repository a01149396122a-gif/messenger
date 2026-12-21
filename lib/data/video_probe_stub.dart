import 'dart:typed_data';

/// نتيجة فحص فيديو في المتصفح: أول فريم كصورة + المدة.
class VideoProbeResult {
  const VideoProbeResult({this.thumbnail, this.duration});

  /// أول فريم كـJPEG، أو null لو المتصفح ما قدرش يسحبه.
  final Uint8List? thumbnail;

  /// مدة الفيديو من `loadedmetadata`، أو null لو مش معروفة.
  final Duration? duration;
}

/// غير الويب: مفيش متصفح، فمفيش فحص.
///
/// الموبايل بياخد المصغرة والمدة من بلجن الفيديو ([VideoService])، والويب
/// هو اللي محتاج المسار ده لأن بلجن الفيديو أندرويد/iOS بس.
Future<VideoProbeResult?> probeVideoBytes(
  Uint8List bytes, {
  required String mime,
  double seekSeconds = 0.5,
  int maxWidth = 480,
}) async =>
    null;
