import 'dart:io';

import 'audio_recorder_adapter.dart';

/// التنفيذ الحقيقي لعمليات الملف المؤقت على الموبايل (والسطح المكتبي).
class IoVoiceTempFileStore implements VoiceTempFileStore {
  const IoVoiceTempFileStore();

  @override
  Future<int> sizeOf(String path) async {
    final file = File(path);
    return await file.exists() ? await file.length() : 0;
  }

  @override
  Future<void> delete(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // ملف مؤقت مش قادر يتمسح: التنظيف الدوري بيتصرف فيه.
    }
  }
}
