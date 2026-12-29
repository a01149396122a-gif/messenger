import 'dart:async';

import 'package:record/record.dart';

import '../../../data/permission_service.dart';
import 'audio_recorder_adapter.dart';

/// تنفيذ [AudioRecorderAdapter] فوق مكتبة `record` اللي في المشروع أصلاً.
///
/// المكتبة نفسها ما بتظهرش برّه الملف ده: الماكينة بتشوف الواجهة بس، فلو
/// المكتبة اتغيّرت أو الويب احتاج مسار تاني، التغيير بيحصل هنا.
class RecordPackageAdapter implements AudioRecorderAdapter {
  RecordPackageAdapter({AudioRecorder? recorder})
      : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;

  @override
  Stream<AudioCaptureState> get stateChanges =>
      _recorder.onStateChanged().map((RecordState state) {
        return switch (state) {
          RecordState.record => AudioCaptureState.recording,
          RecordState.pause => AudioCaptureState.paused,
          RecordState.stop => AudioCaptureState.stopped,
        };
      });

  @override
  Stream<AudioCaptureStop> get stoppedEvents =>
      _recorder.onStopped().map(
            (RecordStop stop) => AudioCaptureStop(
              reason: stop.reason.name,
              error: stop.error,
            ),
          );

  @override
  Future<bool> hasPermission() async {
    try {
      return await _recorder.hasPermission(request: false);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    // بوابة الأذونات في التطبيق واحدة ([PermissionService])، مش سؤال مباشر
    // للمكتبة — نفس الرسالة ونفس معالجة «مرفوض نهائي» زي باقي الأذونات.
    final outcome =
        await PermissionService.instance.ensure(AppPermission.microphone);
    switch (outcome) {
      case PermissionOutcome.granted:
        return true;
      case PermissionOutcome.unsupported:
        // مفيش منصة (اختبار/ويب): بنسيب المكتبة تحاول بنفسها.
        try {
          return await _recorder.hasPermission(request: true);
        } catch (_) {
          return false;
        }
      case PermissionOutcome.denied:
      case PermissionOutcome.blocked:
        return false;
    }
  }

  @override
  Future<void> start({
    required String filePath,
    required int sampleRateHz,
    required int bitRateBps,
  }) async {
    await _recorder.start(
      RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: bitRateBps,
        numChannels: 1,
        sampleRate: sampleRateHz,
      ),
      path: filePath,
    );
  }

  @override
  Future<void> pause() => _recorder.pause();

  @override
  Future<void> resume() => _recorder.resume();

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> cancel() => _recorder.cancel();

  @override
  Future<double> readDbFs() async {
    final amplitude = await _recorder.getAmplitude();
    return amplitude.current;
  }

  /// تحرير الموارد.
  @override
  Future<void> dispose() => _recorder.dispose();
}

/// نسخة بتأجّل إنشاء [RecordPackageAdapter] لحد أول استخدام فعلي.
///
/// ليه؟ إنشاء `AudioRecorder` بيفتح قناة المنصة، وده مش عايزينه يحصل وقت
/// `initState` بتاع الشاشة: الشات بيتفتح في اختبارات الويدجت من غير بلجنات،
/// والمستخدم اللي ما بيسجلش صوت خالص مش محتاج مسجل مفتوح طول ما هو في الشات.
class LazyRecordPackageAdapter implements AudioRecorderAdapter {
  RecordPackageAdapter? _inner;

  RecordPackageAdapter get _adapter => _inner ??= RecordPackageAdapter();

  @override
  Stream<AudioCaptureState> get stateChanges => _adapter.stateChanges;

  @override
  Stream<AudioCaptureStop> get stoppedEvents => _adapter.stoppedEvents;

  @override
  Future<bool> hasPermission() => _adapter.hasPermission();

  @override
  Future<bool> requestPermission() => _adapter.requestPermission();

  @override
  Future<void> start({
    required String filePath,
    required int sampleRateHz,
    required int bitRateBps,
  }) =>
      _adapter.start(
        filePath: filePath,
        sampleRateHz: sampleRateHz,
        bitRateBps: bitRateBps,
      );

  @override
  Future<void> pause() => _adapter.pause();

  @override
  Future<void> resume() => _adapter.resume();

  @override
  Future<String?> stop() => _adapter.stop();

  @override
  Future<void> cancel() async {
    final RecordPackageAdapter? inner = _inner;
    if (inner != null) await inner.cancel();
  }

  @override
  Future<double> readDbFs() => _adapter.readDbFs();

  @override
  Future<void> dispose() async {
    final RecordPackageAdapter? inner = _inner;
    _inner = null;
    if (inner != null) await inner.dispose();
  }
}
