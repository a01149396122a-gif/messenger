import 'dart:typed_data';

/// نسخة غير الويب: مفيش `MediaRecorder` بره المتصفح.
///
/// [VoiceService] بيستخدم `record` على أندرويد، والملف ده بس عشان الكود
/// يتبني على الموبايل من غير ما يشيل `package:web`.
class VoiceRecorderWeb {
  static bool get supported => false;

  static String? supportedMime() => null;

  bool get isRecording => false;

  String get mime => 'audio/mp4';

  String get extension => 'm4a';

  Future<void> start() async {
    throw 'UnsupportedError: التسجيل من المتصفح مش متاح على المنصة دي';
  }

  Future<Uint8List?> stop() async => null;

  Future<void> cancel() async {}
}
