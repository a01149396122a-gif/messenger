import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/design_tokens/voice_tokens.dart';
import 'package:messenger/features/chat/voice/audio_recorder_adapter.dart';
import 'package:messenger/features/chat/voice/voice_record_controller.dart';

/// عدّاد مدة بيتحكم فيه الاختبار.
///
/// الماكينة بتعد بـ[Stopwatch] حقيقي في التطبيق (مشاعة الجهاز بتتغيّر)،
/// والاختبار بيحقن بديل عشان المدة تبقى معروفة بالظبط.
class _FakeWatch implements Stopwatch {
  int _ms = 0;
  bool _running = false;

  void setElapsedMs(int ms) => _ms = ms;

  @override
  Duration get elapsed => Duration(milliseconds: _ms);
  @override
  int get elapsedMicroseconds => _ms * 1000;
  @override
  int get elapsedMilliseconds => _ms;
  @override
  int get elapsedTicks => _ms * 1000;
  @override
  int get frequency => 1000000;
  @override
  bool get isRunning => _running;
  @override
  void reset() => _ms = 0;
  @override
  void start() => _running = true;
  @override
  void stop() => _running = false;
}

class _FakeRecorder implements AudioRecorderAdapter {
  _FakeRecorder({this.permission = true, this.db = -20});

  final StreamController<AudioCaptureState> stateController =
      StreamController<AudioCaptureState>.broadcast(sync: true);
  final StreamController<AudioCaptureStop> stopController =
      StreamController<AudioCaptureStop>.broadcast(sync: true);
  @override
  Stream<AudioCaptureState> get stateChanges => stateController.stream;
  @override
  Stream<AudioCaptureStop> get stoppedEvents => stopController.stream;

  bool permission;
  double db;
  bool throwOnStart = false;
  bool throwOnStop = false;
  bool stopReturnsNull = false;

  int hasPermissionCount = 0;
  int requestCount = 0;
  int startCount = 0;
  int pauseCount = 0;
  int resumeCount = 0;
  int stopCount = 0;
  int cancelCount = 0;
  int disposeCount = 0;
  String? startedPath;
  int? lastSampleRate;
  int? lastBitRate;

  @override
  Future<bool> hasPermission() async {
    hasPermissionCount++;
    return permission;
  }

  @override
  Future<bool> requestPermission() async {
    requestCount++;
    return permission;
  }

  @override
  Future<void> start({
    required String filePath,
    required int sampleRateHz,
    required int bitRateBps,
  }) async {
    startCount++;
    startedPath = filePath;
    lastSampleRate = sampleRateHz;
    lastBitRate = bitRateBps;
    if (throwOnStart) throw StateError('recorder failed');
  }

  @override
  Future<void> pause() async => pauseCount++;

  @override
  Future<void> resume() async => resumeCount++;

  @override
  Future<String?> stop() async {
    stopCount++;
    if (throwOnStop) throw StateError('recorder stop failed');
    return stopReturnsNull ? null : startedPath;
  }

  @override
  Future<void> cancel() async => cancelCount++;

  @override
  Future<void> dispose() async {
    disposeCount++;
    if (!stateController.isClosed) await stateController.close();
    if (!stopController.isClosed) await stopController.close();
  }

  @override
  Future<double> readDbFs() async => db;
}

class _FakeStore implements VoiceTempFileStore {
  _FakeStore({this.size = 4096});

  int size;
  final List<String> deleted = <String>[];

  @override
  Future<int> sizeOf(String path) async => size;

  @override
  Future<void> delete(String path) async => deleted.add(path);
}

class _Harness {
  _Harness({bool permission = true, int size = 4096, double db = -20}) {
    recorder = _FakeRecorder(permission: permission, db: db);
    store = _FakeStore(size: size);
    watch = _FakeWatch();
    controller = VoiceRecordController(
      recorder: recorder,
      fileStore: store,
      buildFilePath: (String id) async => '/tmp/voice_$id.m4a',
      generateLocalId: () => 'voice-1',
      isHighQuality: () => false,
      onReadyToSend: sent.add,
      onQuickTapHint: () => hints++,
      onPermissionDenied: () => denials++,
      onRecorderError: errors.add,
      elapsedWatch: watch,
    );
  }

  late final _FakeRecorder recorder;
  late final _FakeStore store;
  late final _FakeWatch watch;
  late final VoiceRecordController controller;

  final List<RecordedVoicePayload> sent = <RecordedVoicePayload>[];
  final List<Object> errors = <Object>[];
  int hints = 0;
  int denials = 0;

  bool _disposed = false;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    controller.dispose();
  }
}

const Offset _micCenter = Offset(20, 600);

/// بتمسك الزرار: نزول، نافذة التسليح، وبعدها التسجيل شغال.
Future<void> _hold(WidgetTester tester, _Harness h) async {
  h.controller.onPointerDown(_micCenter);
  await tester.pump(const Duration(milliseconds: VoiceTokens.armingDelayMs));
  await tester.pump();
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('اتجاه الإلغاء من الاتجاه (RTL/LTR)', () {
    test('RTL: الإلغاء لليمين', () {
      expect(VoiceRecordController.cancelSwipeDistance(120, TextDirection.rtl),
          120);
      expect(VoiceRecordController.cancelSwipeDistance(-120, TextDirection.rtl),
          -120);
    });

    test('LTR: الإلغاء لليسار', () {
      expect(VoiceRecordController.cancelSwipeDistance(-120, TextDirection.ltr),
          120);
      expect(VoiceRecordController.cancelSwipeDistance(120, TextDirection.ltr),
          -120);
    });

    test('القفل لفوق في الاتجاهين', () {
      expect(VoiceRecordController.lockSwipeDistance(-88), 88);
      expect(VoiceRecordController.lockSwipeDistance(40), -40);
    });
  });

  group('قرار المحور من أول عيّنة (مسار مش نقطة نهاية)', () {
    test('(20, -19) ← إلغاء', () {
      expect(
        VoiceRecordController.axisFromFirstQualifyingSample(
          cancelAxis: 20,
          lockAxis: 19,
        ),
        VoiceDragAxis.cancel,
      );
    });

    test('(19, -20) ← قفل', () {
      expect(
        VoiceRecordController.axisFromFirstQualifyingSample(
          cancelAxis: 19,
          lockAxis: 20,
        ),
        VoiceDragAxis.lock,
      );
    });

    test('تعادل (20, -20) ← إلغاء (اختيار محور بس)', () {
      expect(
        VoiceRecordController.axisFromFirstQualifyingSample(
          cancelAxis: 20,
          lockAxis: 20,
        ),
        VoiceDragAxis.cancel,
      );
    });

    test('قفزة واحدة على النهاية (110, -88) ← إلغاء', () {
      expect(
        VoiceRecordController.axisFromFirstQualifyingSample(
          cancelAxis: 110,
          lockAxis: 88,
        ),
        VoiceDragAxis.cancel,
      );
    });

    test('تحت عتبة الالتزام ← مفيش محور', () {
      expect(
        VoiceRecordController.axisFromFirstQualifyingSample(
          cancelAxis: 10,
          lockAxis: 10,
        ),
        VoiceDragAxis.none,
      );
    });

    test('إلغاء تحت العتبة وقفل فوقها ← قفل', () {
      expect(
        VoiceRecordController.axisFromFirstQualifyingSample(
          cancelAxis: 5,
          lockAxis: 30,
        ),
        VoiceDragAxis.lock,
      );
    });
  });

  group('ماكينة الحالة', () {
    testWidgets('نقرة أسرع من 130ms: مفيش تسجيل ومفيش ملف', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);

      h.controller.onPointerDown(_micCenter);
      await tester.pump(const Duration(milliseconds: 100));
      expect(h.controller.state, VoiceRecordState.arming);

      h.controller.onPointerUp();
      await tester.pump();

      expect(h.controller.state, VoiceRecordState.idle);
      expect(h.recorder.startCount, 0);
      expect(h.hints, 1);
      expect(h.store.deleted, isEmpty);
    });

    testWidgets('بعد 130ms بيدخل holding ويبدأ التسجيل بجودة التوكنز',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);

      await _hold(tester, h);

      expect(h.controller.state, VoiceRecordState.holding);
      expect(h.recorder.startCount, 1);
      expect(h.recorder.lastSampleRate, VoiceTokens.voiceSampleRateHz);
      expect(h.recorder.lastBitRate, VoiceTokens.voiceBitrateLowBps);
      expect(h.recorder.startedPath, '/tmp/voice_voice-1.m4a');
    });

    testWidgets('الجودة العالية بتغيّر البِتريت', (tester) async {
      final recorder = _FakeRecorder();
      final store = _FakeStore();
      final watch = _FakeWatch();
      final controller = VoiceRecordController(
        recorder: recorder,
        fileStore: store,
        buildFilePath: (String id) async => '/tmp/$id.m4a',
        generateLocalId: () => 'v1',
          isHighQuality: () => true,
        onReadyToSend: (_) {},
        onQuickTapHint: () {},
        onPermissionDenied: () {},
        onRecorderError: (_) {},
        elapsedWatch: watch,
      );
      addTearDown(controller.dispose);

      controller.onPointerDown(_micCenter);
      await tester
          .pump(const Duration(milliseconds: VoiceTokens.armingDelayMs));
      await tester.pump();
      await tester.pump();

      expect(recorder.lastBitRate, VoiceTokens.voiceBitrateHighBps);
    });

    testWidgets('RTL: السحب لليمين 110px يلغي ويمسح الملف المؤقت',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onPointerMove(
        _micCenter + const Offset(VoiceTokens.cancelThresholdPx, 0),
        direction: TextDirection.rtl,
      );
      await tester.pump();

      expect(h.controller.state, VoiceRecordState.idle);
      expect(h.recorder.cancelCount, 1);
      expect(h.recorder.disposeCount, 1);
      expect(h.store.deleted, <String>['/tmp/voice_voice-1.m4a']);
      expect(h.sent, isEmpty);
    });

    testWidgets('LTR: السحب لليمين مش إلغاء، والسحب لليسار إلغاء',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onPointerMove(
        _micCenter + const Offset(VoiceTokens.cancelThresholdPx, 0),
        direction: TextDirection.ltr,
      );
      await tester.pump();
      expect(h.controller.state, VoiceRecordState.holding);
      expect(h.recorder.cancelCount, 0);

      h.controller.onPointerMove(
        _micCenter + const Offset(-VoiceTokens.cancelThresholdPx, 0),
        direction: TextDirection.ltr,
      );
      await tester.pump();
      expect(h.controller.state, VoiceRecordState.idle);
      expect(h.recorder.cancelCount, 1);
    });

    testWidgets('السحب الرأسي الواضح ما بيلغيش (بيقفل)', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onPointerMove(
        _micCenter + const Offset(120, -150),
        direction: TextDirection.rtl,
      );
      await tester.pump();

      expect(h.recorder.cancelCount, 0);
      expect(h.controller.state, VoiceRecordState.locked);
      expect(h.controller.cancelProgress.value, 0.0);
    });

    testWidgets('ميل بسيط لليمين مع سحب لفوق ما بيلغيش', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onPointerMove(
        _micCenter + const Offset(20, -40),
        direction: TextDirection.rtl,
      );
      await tester.pump();

      expect(h.recorder.cancelCount, 0);
      expect(h.controller.state, VoiceRecordState.holding);
      expect(h.controller.cancelProgress.value, 0.0);
    });

    testWidgets('مسار (20,-19) وبعده النهاية = إلغاء', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onPointerMove(
        _micCenter + const Offset(20, -19),
        direction: TextDirection.rtl,
      );
      await tester.pump();
      expect(h.controller.cancelProgress.value, greaterThan(0));

      h.controller.onPointerMove(
        _micCenter + const Offset(110, -88),
        direction: TextDirection.rtl,
      );
      await tester.pump();

      expect(h.recorder.cancelCount, 1);
      expect(h.controller.state, VoiceRecordState.idle);
    });

    testWidgets('مسار (19,-20) وبعده النهاية = قفل مش إلغاء', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onPointerMove(
        _micCenter + const Offset(19, -20),
        direction: TextDirection.rtl,
      );
      await tester.pump();
      expect(h.controller.cancelProgress.value, 0.0);

      h.controller.onPointerMove(
        _micCenter + const Offset(110, -88),
        direction: TextDirection.rtl,
      );
      await tester.pump();

      expect(h.recorder.cancelCount, 0);
      expect(h.controller.state, VoiceRecordState.locked);
    });

    testWidgets('تعادل (20,-20) بيختار الإلغاء بس ما بينفذوش', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onPointerMove(
        _micCenter + const Offset(20, -20),
        direction: TextDirection.rtl,
      );
      await tester.pump();

      expect(h.controller.state, VoiceRecordState.holding);
      expect(h.recorder.cancelCount, 0);
      expect(h.controller.cancelProgress.value, closeTo(20 / 110, 1e-9));
      expect(h.controller.lockProgress.value, 0.0);
    });

    testWidgets('السحب لفوق 88px يقفل، وبعده Pause/Resume', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onPointerMove(
        _micCenter + const Offset(0, -VoiceTokens.lockThresholdPx),
        direction: TextDirection.rtl,
      );
      await tester.pump();
      expect(h.controller.state, VoiceRecordState.locked);

      await h.controller.togglePauseResume();
      await tester.pump();
      expect(h.controller.state, VoiceRecordState.paused);
      expect(h.recorder.pauseCount, 1);

      await h.controller.togglePauseResume();
      await tester.pump();
      expect(h.controller.state, VoiceRecordState.locked);
      expect(h.recorder.resumeCount, 1);
    });

    testWidgets('انقطاع اللمس أثناء holding بيقفل (مش بيضيّع الصوت)',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onPointerCancel();
      await tester.pump();

      expect(h.controller.state, VoiceRecordState.locked);
      expect(h.recorder.cancelCount, 0);
    });

    testWidgets('الخلفية أثناء holding بتقفل تلقائيًا', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onAppPaused();
      await tester.pump();

      expect(h.controller.state, VoiceRecordState.locked);
    });

    testWidgets('الرفع بعد القفل مش بيبعت', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onPointerMove(
        _micCenter + const Offset(0, -VoiceTokens.lockThresholdPx),
        direction: TextDirection.rtl,
      );
      await tester.pump();
      expect(h.controller.state, VoiceRecordState.locked);

      h.controller.onPointerUp();
      await tester.pump();
      await tester.pump();

      expect(h.sent, isEmpty);
      expect(h.controller.state, VoiceRecordState.locked);
    });

    testWidgets('الإلغاء مش بيبعت ولا بيقفل', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      await h.controller.cancelRecording();
      await tester.pump();
      h.controller.onPointerUp();
      await tester.pump();

      expect(h.sent, isEmpty);
      expect(h.controller.state, VoiceRecordState.idle);
      expect(h.recorder.cancelCount, 1);
      expect(h.recorder.stopCount, 0);
    });

    testWidgets('مدة أقل من الحد الأدنى (700ms): مسح صامت ومفيش إرسال', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.watch.setElapsedMs(VoiceTokens.minRecordingMs - 100);
      h.controller.onPointerUp();
      await tester.pump();
      await tester.pump();

      expect(h.sent, isEmpty);
      expect(h.controller.state, VoiceRecordState.idle);
      expect(h.store.deleted, isNotEmpty);
      expect(h.hints, 1);
    });

    testWidgets('مدة الحد الأدنى أو أكتر: حمولة كاملة بالموجة', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      // نخلي عيّنات الموجة تتسجل قبل القفل.
      h.recorder.db = -10;
      await tester.pump(
        const Duration(milliseconds: VoiceTokens.sampleIntervalMs),
      );
      await tester.pump();
      expect(h.controller.waveform.sampleCount, greaterThan(0));

      h.watch.setElapsedMs(1500);
      h.controller.onPointerUp();
      await tester.pump();
      await tester.pump();

      expect(h.sent.length, 1);
      final payload = h.sent.single;
      expect(payload.durationMs, 1500);
      expect(payload.localId, 'voice-1');
      expect(payload.localPath, '/tmp/voice_voice-1.m4a');
      expect(payload.byteSize, 4096);
      expect(payload.waveformQuantized.length, VoiceTokens.persistedBars);
      expect(h.controller.state, VoiceRecordState.idle);
      expect(h.recorder.disposeCount, 1);
    });

    testWidgets('الإذن مرفوض: مفيش تسجيل ونداء التنبيه مرة واحدة',
        (tester) async {
      final h = _Harness(permission: false);
      addTearDown(h.dispose);

      h.controller.onPointerDown(_micCenter);
      await tester
          .pump(const Duration(milliseconds: VoiceTokens.armingDelayMs));
      await tester.pump();
      await tester.pump();

      expect(h.denials, 1);
      expect(h.recorder.startCount, 0);
      expect(h.controller.state, VoiceRecordState.idle);
    });

    testWidgets('فشل بدء المسجل بيرجّع idle وبيبعت الخطأ', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.recorder.throwOnStart = true;

      h.controller.onPointerDown(_micCenter);
      await tester
          .pump(const Duration(milliseconds: VoiceTokens.armingDelayMs));
      await tester.pump();
      await tester.pump();

      expect(h.errors.length, 1);
      expect(h.controller.state, VoiceRecordState.idle);
      expect(h.recorder.cancelCount, 1);
      expect(h.recorder.disposeCount, 1);
    });

    testWidgets(
        'رفع الإصبع أثناء نافذة التسليح بعد فتح الإذن مش بيسيب تسجيل شغال',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);

      h.controller.onPointerDown(_micCenter);
      await tester
          .pump(const Duration(milliseconds: VoiceTokens.armingDelayMs));
      // الرفع قبل ما سلسلة بدء التسجيل تخلص.
      h.controller.onPointerUp();
      await tester.pump();
      await tester.pump();

      expect(h.controller.state, VoiceRecordState.idle);
      expect(h.hints, 1);
    });

    testWidgets('الموجة بتتغذى من قراءة dBFS الحقيقية', (tester) async {
      final h = _Harness(db: -5);
      addTearDown(h.dispose);
      await _hold(tester, h);

      await tester.pump(
        const Duration(milliseconds: VoiceTokens.sampleIntervalMs),
      );
      await tester.pump();
      await tester.pump();

      expect(h.controller.waveform.sampleCount, greaterThan(0));
      expect(h.controller.waveform.liveSamples.value.last, greaterThan(0.0));
    });

    testWidgets('فشل stop يحرر المسجل ويرجع idle من غير إرسال',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);
      h.watch.setElapsedMs(1500);
      h.recorder.throwOnStop = true;

      h.controller.onPointerUp();
      await tester.pump();
      await tester.pump();

      expect(h.controller.state, VoiceRecordState.idle);
      expect(h.recorder.cancelCount, 1);
      expect(h.recorder.disposeCount, 1);
      expect(h.errors, hasLength(1));
      expect(h.sent, isEmpty);
    });

    testWidgets('قفل الشاشة لا يوقف التسجيل، ومقاطعة المنصة تلغيه',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.controller.onAppPaused();
      // **`locked` مش `holding`.** التطبيق راح للخلفية والإصبع لسه على الزرار:
      // الإيماءة نفسها اتقطعت، ولو الحالة فضلت `holding` الإصبع مش هيرجع يرفع
      // في الوقت الصح والصوت يضيع. التثبيت **مش** بيوقف التسجيل (نفس اللي
      // بيعمله `onPointerCancel`)، فمضمون التست ده — «قفل الشاشة مايوقفش
      // التسجيل» — لسه متحقق، ومقاطعة المنصة بعد كده لسه بتلغي.
      expect(h.controller.state, VoiceRecordState.locked);
      expect(h.recorder.cancelCount, 0);

      h.recorder.stateController.add(AudioCaptureState.paused);
      await tester.pump();
      await tester.pump();

      expect(h.controller.state, VoiceRecordState.idle);
      expect(h.recorder.cancelCount, 1);
      expect(h.recorder.disposeCount, 1);
      expect(h.sent, isEmpty);
    });

    testWidgets('حدث stopped من المنصة يلغي التسجيل من غير إرسال',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _hold(tester, h);

      h.recorder.stopController.add(
        const AudioCaptureStop(reason: 'interruption'),
      );
      await tester.pump();
      await tester.pump();

      expect(h.controller.state, VoiceRecordState.idle);
      expect(h.recorder.cancelCount, 1);
      expect(h.recorder.disposeCount, 1);
      expect(h.sent, isEmpty);
    });

    testWidgets('dispose أثناء التسجيل يقفل المؤقتات', (tester) async {
      final h = _Harness();
      await _hold(tester, h);

      expect(() => h.controller.dispose(), returnsNormally);
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
