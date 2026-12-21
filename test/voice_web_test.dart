@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/voice_recorder_web.dart';

/// تسجيل الصوت على الويب — بيتشغّل في متصفح حقيقي (flutter test --platform chrome).
///
/// اللي بنتأكد منه: الصيغة اللي المتصفح بيسجل بيها مسموحة في الباكيت
/// (mp4/ogg، مش webm)، وإن التسجيل بيمشي فعلًا ويرجّع بايتس صوت حقيقية
/// بدل ما يقف عند "مفيش مسار على الويب".
void main() {
  test('الصيغة المختارة مسموحة في الباكيت', () {
    final mime = VoiceRecorderWeb.supportedMime();
    expect(mime, isNotNull, reason: 'مفيش MediaRecorder بصيغة مدعومة');
    expect(const <String>['audio/mp4', 'audio/ogg;codecs=opus'], contains(mime));
    expect(mime!.contains('webm'), isFalse, reason: 'webm مرفوض في الباكيت');
  });

  test('التسجيل بيرجّع بايتس صوت صالحة', () async {
    final recorder = VoiceRecorderWeb();
    if (!VoiceRecorderWeb.supported) {
      return; // متصفح قديم: مش بنفشل التست، بس مفيش تسجيل.
    }
    try {
      await recorder.start();
    } on VoiceRecorderError catch (error) {
      // مفيش ميك في البيئة دي (كروم هيدلس من غير جهاز وهمي).
      expect(
        error.message.toLowerCase(),
        anyOf(contains('notfound'), contains('notallowed'), contains('notreadable')),
        reason: 'سبب فشل غريب: ${error.message}',
      );
      return;
    }
    expect(recorder.isRecording, isTrue);
    // ثانية وشوية صوت حقيقي.
    await Future<void>.delayed(const Duration(milliseconds: 1200)); // design-lint: ok
    final bytes = await recorder.stop();
    expect(bytes, isNotNull);
    final data = bytes!;
    expect(data.lengthInBytes, greaterThan(1024));
    // مش صمت فاضي: الملف بيتعرّف عليه من أول بايتاته.
    final head = String.fromCharCodes(data.sublist(0, 8));
    expect(
      head.contains('ftyp') || data[0] == 0x4F, // mp4 ftyp أو OggS
      isTrue,
      reason: 'البايتات مش صوت معروف: $head',
    );
  });
}
