// fake recorder: بيرجّع تسجيل حقيقي بالبايتات، وتسجيل صفر بايت.
//
// السبب: كل تستات الصوت عندنا بتفترض إن التسجيل نجح — مفيش ولا تست بيسأل
// «لو الميك رجّع ٠ بايت، إيه اللي بيوصل للمستخدم؟». النتيجة إن رسالة صوت
// فاضية تعدي كل التستات وتوصل للمستخدم.
//
// الاستخدام:
//   FakeVoiceRecorder.installEmpty();
//   ... اضغط الميك ووقف ...
//   expect(FakeVoiceRecorder.lastReturned, isNull);
import 'dart:typed_data';

import 'package:messenger/data/voice_service.dart';

class FakeVoiceRecorder {
  FakeVoiceRecorder._();

  /// آخر حاجة رجّعها التسجيل (null = اترفض).
  static RecordedVoice? lastReturned;

  /// عدد مرات stop — التست بيتأكد إن الضغط وصل للمسجل فعلًا.
  static int stops = 0;

  /// تسجيل سليم: بايتات حقيقية (٤ كيلو) ومدة ثانيتين.
  static void installValid({int bytes = 4096, int ms = 2000}) {
    stops = 0;
    lastReturned = null;
    VoiceService.debugStopOverride = () async {
      stops++;
      final rec = RecordedVoice.bytes(
        bytes: Uint8List(bytes),
        name: 'voice_test.m4a',
        duration: Duration(milliseconds: ms),
        size: bytes,
        mime: 'audio/mp4',
      );
      lastReturned = rec;
      return rec;
    };
  }

  /// تسجيل صفر بايت — الحالة اللي مفيش عليها ولا تست.
  static void installEmpty() {
    stops = 0;
    lastReturned = null;
    VoiceService.debugStopOverride = () async {
      stops++;
      // التسجيل بيرفض الحجم ده بنفسه (أقل من ١ كيلو) ويرجّع null.
      final rec = RecordedVoice.bytes(
        bytes: Uint8List(0),
        name: 'voice_test.m4a',
        duration: const Duration(milliseconds: 1500),
        size: 0,
        mime: 'audio/mp4',
      );
      lastReturned = null;
      return rec.size < 1024 ? null : rec;
    };
  }

  /// التسجيل بيرمي (الميك اتقفل في النص).
  static void installThrows() {
    stops = 0;
    lastReturned = null;
    VoiceService.debugStopOverride = () async {
      stops++;
      throw Exception('mic unplugged');
    };
  }

  static void uninstall() {
    VoiceService.debugStopOverride = null;
  }
}
