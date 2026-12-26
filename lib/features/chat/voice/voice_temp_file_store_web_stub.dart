import 'dart:typed_data';

import 'audio_recorder_adapter.dart';

/// تسجيل صوتي في الذاكرة: البايتس ونوعها زي ما المتصفح رجّعهم.
typedef VoiceBlob = ({Uint8List bytes, String mime});

/// نسخة غير الويب: مفيش `blob:` ولا تسجيل في الذاكرة بره المتصفح.
///
/// الملف ده بس عشان `chat_screen` يتبني على الموبايل من غير ما يشيل
/// `package:web`. على الموبايل المخزن الشغال هو `IoVoiceTempFileStore`.
class WebVoiceTempFileStore implements VoiceTempFileStore {
  @override
  Future<int> sizeOf(String path) async => 0;

  @override
  Future<void> delete(String path) async {}

  Future<VoiceBlob?> bytesOf(String path) async => null;
}
