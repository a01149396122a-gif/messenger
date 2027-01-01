import 'dart:async';

import 'audio_recorder_adapter.dart';

/// نسخة غير الويب: مفيش `MediaRecorder` بره المتصفح.
///
/// الملف ده بس عشان `chat_screen` يتبنى على الموبايل من غير ما يشيل
/// `package:web`. على الموبايل المسجل الشغال هو `LazyRecordPackageAdapter`.
class WebAudioRecorderAdapter implements AudioRecorderAdapter {
  static final Stream<AudioCaptureState> _noStates =
      const Stream<AudioCaptureState>.empty();
  static final Stream<AudioCaptureStop> _noStops =
      const Stream<AudioCaptureStop>.empty();

  String get mime => '';

  @override
  Stream<AudioCaptureState> get stateChanges => _noStates;

  @override
  Stream<AudioCaptureStop> get stoppedEvents => _noStops;

  @override
  Future<bool> hasPermission() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> start({
    required String filePath,
    required int sampleRateHz,
    required int bitRateBps,
  }) async {
    throw StateError('MediaRecorder not supported on this platform');
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<String?> stop() async => null;

  @override
  Future<void> cancel() async {}

  @override
  Future<double> readDbFs() async => -160;

  @override
  Future<void> dispose() async {}
}
