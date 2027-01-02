import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/design_tokens/voice_tokens.dart';
import '../../../core/haptics/app_haptics.dart';
import 'audio_recorder_adapter.dart';
import 'waveform_engine.dart';
import '../../../core/timeouts.dart';

/// حالات زرار الريكورد.
///
/// ممنوع `bool isRecording`: المستخدم بيسحب للقفل، بيوقف مؤقت، بيجيله مكالمة
/// في النص، أو بيرفع إصبعه قبل الـ130ms — وكل واحدة من دول ليها معنى مختلف.
enum VoiceRecordState {
  /// مفيش تسجيل ومفيش لمس.
  idle,

  /// الإصبع نزل، ومستنيين نافذة الـ130ms نفرّق بيها بين نقرة وتسجيل.
  arming,

  /// بنسجل والإصبع لسه على الزرار.
  holding,

  /// التسجيل مثبّت — المستخدم شال إصبعه والتسجيل مكمّل.
  locked,

  /// التسجيل مثبّت وموقوف مؤقتًا.
  paused,

  /// التسجيل وصل سقف المدة ووقف لوحده — مستني قرار المستخدم: يبعت أو يلغي.
  limitReached,

  /// بنقفل الملف ونجهّزه للإرسال.
  finalizing,

  /// اتلغى وبنمسح الملف المؤقت (مرحلة عابرة قبل الرجوع لـ[idle]).
  canceled,
}

/// اتجاه السحب اللي المستخدم قصده، بيتحدد مرة واحدة لكل لمسة.
enum VoiceDragAxis { none, cancel, lock }

/// ماكينة حالة التسجيل الصوتي.
///
/// بتشتغل مع أي [AudioRecorderAdapter]، بتعد الوقت بـ[Stopwatch] (مشاعة
/// الجهاز بتتغيّر والساعة مش مصدر موثوق للمدة)، وبتقرأ اتجاه السحب من
/// [TextDirection] اللي جاي من `Directionality.of(context)` — مفيش `dx < -110`
/// ثابت في الكود، عشان العربي ما يبقاش معكوس.
///
/// ## ملكية أحداث اللمس (شرط أساسي لأي ربط في الواجهة)
///
/// الماكينة دي هي صاحبة *حالة* المؤشر، مش صاحبة الويدجت. اللي بيربطها لازم
/// يضمن حاجتين:
///
/// 1. **مصدر واحد ثابت للأحداث.** أول حدث ([onPointerDown]) ممكن ييجي من
///    زرار المايك، لكن كل اللي بعده (تحريك/رفع/إلغاء) لازم ييجي من ويدجت
///    **بيفضل في الشجرة** طول الإيماءة — يعني شريط التسجيل نفسه. لو الواجهة
///    بتستبدل الكومبوزر كله بشريط التسجيل لحظة بدء التسجيل (زي ما الكود
///    الحالي بيعمل)، فالشريط هو اللي بيستقبل الإيماءة من أول لحظة، والمايك
///    بيتحوّل بـ`Transform`/`AnimatedSwitcher` جواه بدل ما يتشال.
/// 2. **مفيش حذف للويدجت اللي استقبل النزول.** أي `Listener` بيستقبل
///    `onPointerDown` لازم يفضل حي لحد `onPointerUp`؛ الحركة بـ`Transform`
///    أو تغيير الحجم مش بتقطع مسار المؤشر، لكن الفك من الشجرة بيقطعه.
///
/// ولو حصل قطع رغم كده (مكالمة أو إيماءة نظام)، [onPointerCancel] بيقفل
/// التسجيل. قفل الشاشة/الخلفية ما بيوقفش الالتقاط؛ انقطاع المنصة نفسه
/// بيرجع للـidle من غير إرسال تلقائي. والماكينة بتاخد إحداثيات **عامة**
/// (global) مش محلية، فأي ويدجت في الشجرة يقدر يغذّيها من غير حساب موضع.
class VoiceRecordController extends ChangeNotifier {
  VoiceRecordController({
    required AudioRecorderAdapter recorder,
    required VoiceTempFileStore fileStore,
    required Future<String> Function(String localId) buildFilePath,
    required String Function() generateLocalId,
    required bool Function() isHighQuality,
    required void Function(RecordedVoicePayload payload) onReadyToSend,
    required VoidCallback onQuickTapHint,
    required VoidCallback onPermissionDenied,
    required void Function(Object error) onRecorderError,
    VoidCallback? onLimitReached,
    Stopwatch? elapsedWatch,
  })  : _recorder = recorder,
        _fileStore = fileStore,
        _buildFilePath = buildFilePath,
        _generateLocalId = generateLocalId,
        _isHighQuality = isHighQuality,
        _onReadyToSend = onReadyToSend,
        _onQuickTapHint = onQuickTapHint,
        _onPermissionDenied = onPermissionDenied,
        _onRecorderError = onRecorderError,
        _onLimitReached = onLimitReached,
        _elapsedWatch = elapsedWatch ?? Stopwatch();

  final AudioRecorderAdapter _recorder;
  final VoiceTempFileStore _fileStore;
  final Future<String> Function(String localId) _buildFilePath;
  final String Function() _generateLocalId;
  final bool Function() _isHighQuality;
  final void Function(RecordedVoicePayload payload) _onReadyToSend;
  final VoidCallback _onQuickTapHint;
  final VoidCallback _onPermissionDenied;
  final void Function(Object error) _onRecorderError;
  final VoidCallback? _onLimitReached;

  /// عدّاد المدة. بيتحقن في الاختبارات، وفي التطبيق [Stopwatch] عادي.
  final Stopwatch _elapsedWatch;

  final WaveformEngine waveform = WaveformEngine();

  /// مدة التسجيل الحالية (للعداد في الشريط).
  final ValueNotifier<Duration> elapsed =
      ValueNotifier<Duration>(Duration.zero);

  /// تقدّم سحب الإلغاء 0..1.
  final ValueNotifier<double> cancelProgress = ValueNotifier<double>(0.0);

  /// تقدّم سحب القفل 0..1.
  final ValueNotifier<double> lockProgress = ValueNotifier<double>(0.0);

  VoiceRecordState _state = VoiceRecordState.idle;
  VoiceRecordState get state => _state;

  Offset? _origin;
  VoiceDragAxis _axis = VoiceDragAxis.none;
  Timer? _armTimer;
  Timer? _sampleTimer;
  String? _activeLocalId;
  String? _activePath;
  bool _midCancelHapticFired = false;
  bool _midLockHapticFired = false;
  bool _samplingInFlight = false;
  bool _disposed = false;
  bool _localPauseInFlight = false;
  Timer? _localPauseEventTimer;
  StreamSubscription<AudioCaptureState>? _platformStateSub;
  StreamSubscription<AudioCaptureStop>? _platformStoppedSub;
  Future<void>? _releaseFuture;

  /// رقم الجلسة: بيزيد مع كل رجوع لـ[idle]، فأي `await` قديم بيلاقي الرقم
  /// اتغيّر وبيبطّل بدل ما يكتب على جلسة تانية.
  int _session = 0;

  // ------------------------------------------------------------- اللمس

  void onPointerDown(Offset globalPosition) {
    if (_disposed || _state != VoiceRecordState.idle) return;
    _origin = globalPosition;
    _axis = VoiceDragAxis.none;
    _midCancelHapticFired = false;
    _midLockHapticFired = false;
    cancelProgress.value = 0.0;
    lockProgress.value = 0.0;
    _setState(VoiceRecordState.arming);

    _armTimer?.cancel();
    _armTimer = Timer(
      const Duration(milliseconds: VoiceTokens.armingDelayMs),
      () => unawaited(_beginRecording()),
    );
  }

  /// مسافة السحب ناحية الإلغاء بإشارتها، حسب اتجاه الواجهة.
  ///
  /// في العربي (RTL) المايك في آخر الشريط (يسار)، والسحب للإلغاء بيكون
  /// لليمين (+dx). في الإنجليزي بيكون لليسار (-dx). الإشارة بتتحدد من
  /// الاتجاه، مش من رقم مكتوب في الكود.
  static double cancelSwipeDistance(double dx, TextDirection direction) =>
      direction == TextDirection.rtl ? dx : -dx;

  /// مسافة السحب لأعلى (القفل) بإشارتها.
  static double lockSwipeDistance(double dy) => -dy;

  /// قرار المحور من أول عيّنة عدّت عتبة الالتزام.
  ///
  /// المسار هو اللي بيحدد النتيجة، مش نقطة النهاية:
  /// * أول عيّنة عدّت العتبة كانت أفقية غالبًا (20, -19) ← إلغاء.
  /// * أول عيّنة عدّت العتبة كانت رأسية غالبًا (19, -20) ← قفل.
  /// * تعادل (20, -20) ← إلغاء، وده مجرد اختيار للمحور: التنفيذ لسه محتاج
  ///   المسافة الكاملة [VoiceTokens.cancelThresholdPx].
  /// * قفزة واحدة من النزول على النهاية (110, -88) ← إلغاء، لأن أول عيّنة
  ///   عدّت العتبة هي نفسها النهاية.
  ///
  /// القفل بياخد المحور لما الإلغاء ما يعدّيش العتبة، أو لما المسافة الرأسية
  /// تكون أكبر — فالسحب لفوق بوضوح ما بيفعّلش إلغاء بالغلط.
  static VoiceDragAxis axisFromFirstQualifyingSample({
    required double cancelAxis,
    required double lockAxis,
  }) {
    final cancelQualifies = cancelAxis > VoiceTokens.axisCommitPx;
    final lockQualifies = lockAxis > VoiceTokens.axisCommitPx;
    if (!cancelQualifies && !lockQualifies) return VoiceDragAxis.none;
    if (cancelQualifies && cancelAxis >= lockAxis) return VoiceDragAxis.cancel;
    return VoiceDragAxis.lock;
  }

  /// تتبع الإصبع.
  ///
  /// [direction] هي `Directionality.of(context)`.
  void onPointerMove(Offset globalPosition,
      {required TextDirection direction}) {
    if (_disposed || _origin == null || _state != VoiceRecordState.holding) {
      return;
    }

    final delta = globalPosition - _origin!;
    final cancelAxis = cancelSwipeDistance(delta.dx, direction);
    final lockAxis = lockSwipeDistance(delta.dy);

    // الاتجاه بيتحدد مرة واحدة، من أول عيّنة عدّت عتبة الالتزام — مش من
    // آخر موضع. الإصبع اللي بيرسم مسار (20, -19) غير الإصبع اللي بيرسم
    // (19, -20) حتى لو الاتنين وقفوا على نفس النقطة.
    if (_axis == VoiceDragAxis.none) {
      final decided = axisFromFirstQualifyingSample(
        cancelAxis: cancelAxis,
        lockAxis: lockAxis,
      );
      if (decided == VoiceDragAxis.none) return;
      _axis = decided;
    }

    if (_axis == VoiceDragAxis.cancel) {
      final p = (cancelAxis / VoiceTokens.cancelThresholdPx).clamp(0.0, 1.0);
      cancelProgress.value = p;
      lockProgress.value = 0.0;
      if (p >= VoiceTokens.hapticMidProgress && !_midCancelHapticFired) {
        _midCancelHapticFired = true;
        _hapticTick();
      }
      if (p >= 1.0) {
        unawaited(cancelRecording());
      }
    } else if (_axis == VoiceDragAxis.lock) {
      final p = (lockAxis / VoiceTokens.lockThresholdPx).clamp(0.0, 1.0);
      lockProgress.value = p;
      cancelProgress.value = 0.0;
      if (p >= VoiceTokens.hapticMidProgress && !_midLockHapticFired) {
        _midLockHapticFired = true;
        _hapticTick();
      }
      if (p >= 1.0) {
        _lockRecording();
      }
    }
  }

  void onPointerUp() {
    if (_disposed) return;
    _armTimer?.cancel();

    if (_state == VoiceRecordState.arming) {
      // نقرة أسرع من نافذة التسليح: مفيش تسجيل ومفيش ملف.
      _resetToIdle();
      _onQuickTapHint();
      return;
    }
    if (_state == VoiceRecordState.holding) {
      unawaited(sendRecording());
    }
  }

  void onPointerCancel() {
    if (_disposed) return;
    _armTimer?.cancel();
    if (_state == VoiceRecordState.arming) {
      _resetToIdle();
    } else if (_state == VoiceRecordState.holding) {
      // اللمس اتقطع (مكالمة جاية أو إيماءة نظام): نثبّت التسجيل ولا نضيّع
      // صوت المستخدم أبدًا.
      _lockRecording();
    }
  }

  /// استدعيها من `WidgetsBindingObserver` عند `AppLifecycleState.paused`.
  void onAppPaused() {
    if (_disposed) return;
    // الشاشة اتقفلت أو التطبيق راح للخلفية والإصبع لسه على الزرار: الإيماءة
    // نفسها اتقطعت، والإصبع مش هيرجع يرفع في الوقت الصح — فلو سيبنا الحالة
    // `holding` الصوت بيضيع. بنثبّت التسجيل زي `onPointerCancel` بالظبط.
    //
    // التثبيت **مش** بيوقف التسجيل: التسجيل بيكمل لحد ما المستخدم يرجع
    // ويبعته أو يلغيه — فالشرط القديم («must not stop capture») لسه متحقق.
    // مقاطعة صوت مكالمة جاية لسه بتتعالج من state stream بتاع المسجّل.
    if (_state == VoiceRecordState.holding) _lockRecording();
  }

  // -------------------------------------------------------- دورة التسجيل

  Future<void> _beginRecording() async {
    if (_disposed || _state != VoiceRecordState.arming) return;
    final session = _session;

    bool stale() =>
        _disposed || _session != session || _state != VoiceRecordState.arming;

    try {
      var granted = await _recorder.hasPermission();
      if (stale()) return;
      if (!granted) {
        granted = await _recorder.requestPermission();
        if (stale()) return;
      }
      if (!granted) {
        _resetToIdle();
        _onPermissionDenied();
        return;
      }

      final localId = _generateLocalId();
      final path = await _buildFilePath(localId);
      if (stale()) return;

      _activeLocalId = localId;
      _activePath = path;
      await _listenToPlatform(session);
      if (stale()) {
        await _releaseRecorder(cancel: true);
        await _deleteTempFile(path);
        return;
      }

      waveform.reset();
      _elapsedWatch
        ..reset()
        ..start();
      elapsed.value = Duration.zero;

      await _recorder.start(
        filePath: path,
        sampleRateHz: VoiceTokens.voiceSampleRateHz,
        bitRateBps: _isHighQuality()
            ? VoiceTokens.voiceBitrateHighBps
            : VoiceTokens.voiceBitrateLowBps,
      );

      // لو الإصبع اتشال أثناء فتح الإذن أو بدء المكتبة: نقفل ونمسح.
      if (stale()) {
        await _releaseRecorder(cancel: true);
        return;
      }

      _hapticMedium();
      _setState(VoiceRecordState.holding);
      _startSamplingLoop();
    } catch (e) {
      await _releaseRecorder(cancel: true);
      _resetToIdle();
      _onRecorderError(e);
    }
  }

  void _startSamplingLoop() {
    _sampleTimer?.cancel();
    _sampleTimer = Timer.periodic(
      const Duration(milliseconds: VoiceTokens.sampleIntervalMs),
      (_) => unawaited(_tickSample()),
    );
  }

  Future<void> _tickSample() async {
    if (_disposed ||
        (_state != VoiceRecordState.holding &&
            _state != VoiceRecordState.locked)) {
      return;
    }
    elapsed.value = _elapsedWatch.elapsed;
    // سقف المدة: بنوقف التسجيل ونسيب القرار للمستخدم.
    if (_elapsedWatch.elapsedMilliseconds >= VoiceTokens.maxRecordingMs) {
      await _reachLimit();
      return;
    }
    if (_samplingInFlight) return;
    _samplingInFlight = true;
    try {
      final db = await _recorder.readDbFs();
      if (!_disposed &&
          (_state == VoiceRecordState.holding ||
              _state == VoiceRecordState.locked)) {
        waveform.pushDbFs(db);
      }
    } catch (_) {
      // قراءة واحدة فشلت: مش سبب لوقف التسجيل.
    } finally {
      _samplingInFlight = false;
    }
  }

  /// وصلنا سقف المدة: نوقف التسجيل ونستنى المستخدم يختار.
  ///
  /// مش بنبعت ومش بنلغي من عندنا: الصوت بتاع المستخدم، والقرار بتاعه.
  Future<void> _reachLimit() async {
    if (_disposed ||
        (_state != VoiceRecordState.holding &&
            _state != VoiceRecordState.locked)) {
      return;
    }
    _sampleTimer?.cancel();
    _elapsedWatch.stop();
    elapsed.value = const Duration(milliseconds: VoiceTokens.maxRecordingMs);
    _localPauseInFlight = true;
    _localPauseEventTimer?.cancel();
      _localPauseEventTimer = Timer(Timeouts.pauseSettle, () {
      _localPauseInFlight = false;
      _localPauseEventTimer = null;
    });
    try {
      await _recorder.pause();
    } catch (_) {
      // فشل الإيقاف المؤقت يسيب المايك محجوز: نلغي ونحرر بدل استمرار التسجيل.
      await cancelRecording();
      _onRecorderError(StateError('recorder pause failed at duration limit'));
      return;
    }
    if (_disposed ||
        (_state != VoiceRecordState.holding &&
            _state != VoiceRecordState.locked)) {
      return;
    }
    _hapticHeavy();
    _setState(VoiceRecordState.limitReached);
    _onLimitReached?.call();
  }

  void _lockRecording() {
    if (_disposed || _state != VoiceRecordState.holding) return;
    cancelProgress.value = 0.0;
    lockProgress.value = 1.0;
    _hapticHeavy();
    _setState(VoiceRecordState.locked);
  }

  /// Pause / Resume للتسجيل المثبّت.
  Future<void> togglePauseResume() async {
    if (_disposed) return;
    final bool pausing = _state == VoiceRecordState.locked;
    if (pausing) {
      _localPauseInFlight = true;
      _localPauseEventTimer?.cancel();
      _localPauseEventTimer = Timer(Timeouts.pauseSettle, () {
        _localPauseInFlight = false;
        _localPauseEventTimer = null;
      });
    }
    try {
      if (pausing) {
        await _recorder.pause();
        _elapsedWatch.stop();
        _sampleTimer?.cancel();
        _hapticLight();
        _setState(VoiceRecordState.paused);
      } else if (_state == VoiceRecordState.paused) {
        await _recorder.resume();
        _elapsedWatch.start();
        _startSamplingLoop();
        _hapticLight();
        _setState(VoiceRecordState.locked);
      }
    } catch (e) {
      await cancelRecording();
      _onRecorderError(e);
    }
  }

  /// إلغاء التسجيل: إيقاف المكتبة، مسح الملف المؤقت، رجوع لـ[idle].
  Future<void> cancelRecording() async {
    if (_disposed ||
        _state == VoiceRecordState.idle ||
        _state == VoiceRecordState.canceled) {
      return;
    }
    _armTimer?.cancel();
    _sampleTimer?.cancel();
    _elapsedWatch.stop();
    _setState(VoiceRecordState.canceled);
    _hapticLight();

    final path = _activePath;
    try {
      await _releaseRecorder(cancel: true);
    } finally {
      await _deleteTempFile(path);
      _resetToIdle();
    }
  }

  /// قفل التسجيل وترجيع الحمولة الجاهزة للإرسال.
  Future<void> sendRecording() async {
    if (_disposed ||
        (_state != VoiceRecordState.holding &&
            _state != VoiceRecordState.locked &&
            _state != VoiceRecordState.paused &&
            _state != VoiceRecordState.limitReached)) {
      return;
    }

    _sampleTimer?.cancel();
    _elapsedWatch.stop();
    final durationMs = _elapsedWatch.elapsedMilliseconds;
    final localId = _activeLocalId;
    final fallbackPath = _activePath;

    _setState(VoiceRecordState.finalizing);

    if (durationMs < VoiceTokens.minRecordingMs || localId == null) {
      await _releaseRecorder(cancel: true);
      await _deleteTempFile(fallbackPath);
      _resetToIdle();
      _onQuickTapHint();
      return;
    }

    RecordedVoicePayload? payload;
    Object? failure;
    try {
      // `stop()` ممكن ترجّع نص **فاضي** مش null، و`??` مش بتمسك الفاضي —
      // فالماكينة كانت بتكمل بمسار فاضي. بنعالج الحالتين.
      final stopped = await _recorder.stop();
      final finalPath =
          (stopped == null || stopped.isEmpty) ? fallbackPath : stopped;
      if (finalPath != null && finalPath.isNotEmpty) {
        final size = await _fileStore.sizeOf(finalPath);
        if (size >= VoiceTokens.minVoiceFileBytes) {
          payload = RecordedVoicePayload(
            localId: localId,
            localPath: finalPath,
            durationMs: durationMs,
            byteSize: size,
            waveformQuantized: waveform.exportQuantized(),
          );
        } else {
          await _deleteTempFile(finalPath);
        }
      }
    } catch (e) {
      failure = e;
      await _safeCancelRecorder();
      await _deleteTempFile(fallbackPath);
    } finally {
      await _releaseRecorder();
    }

    _resetToIdle();
    if (failure != null) {
      _onRecorderError(failure);
      return;
    }
    if (payload == null) {
      return;
    }
    _hapticMedium();
    _onReadyToSend(payload);
  }

  // ------------------------------------------------------------ أدوات

  // كل اهتزاز في التطبيق بيعدي على بوابة واحدة ([AppHaptics])، وهي اللي
  // بتحترم مفتاح «الاهتزازات» في الإعدادات — مفيش نداء مباشر لـ
  // HapticFeedback هنا.
  void _hapticLight() => AppHaptics.trigger(AppHaptic.light);

  void _hapticMedium() => AppHaptics.trigger(AppHaptic.medium);

  void _hapticHeavy() => AppHaptics.trigger(AppHaptic.heavy);

  void _hapticTick() => AppHaptics.trigger(AppHaptic.selection);

  void _setState(VoiceRecordState next) {
    if (_disposed || _state == next) return;
    _state = next;
    notifyListeners();
  }

  Future<void> _listenToPlatform(int session) async {
    _cancelPlatformListeners();
    _platformStateSub = _recorder.stateChanges.listen(
      (AudioCaptureState state) {
        if (_disposed || _session != session) return;
        final active = _state == VoiceRecordState.arming ||
            _state == VoiceRecordState.holding ||
            _state == VoiceRecordState.locked ||
            _state == VoiceRecordState.paused ||
            _state == VoiceRecordState.limitReached;
        if (!active) return;
        if (state == AudioCaptureState.paused) {
          if (_localPauseInFlight) {
            _localPauseInFlight = false;
            _localPauseEventTimer?.cancel();
            _localPauseEventTimer = null;
            return;
          }
          // The plugin pauses and releases its audio session on an incoming
          // call. Cancel instead of preserving a draft or resuming it later.
          unawaited(cancelRecording());
        } else if (state == AudioCaptureState.stopped) {
          unawaited(cancelRecording());
        }
      },
      onError: (Object error, StackTrace stack) {
        if (_disposed || _session != session) return;
        final active = _state == VoiceRecordState.arming ||
            _state == VoiceRecordState.holding ||
            _state == VoiceRecordState.locked ||
            _state == VoiceRecordState.paused;
        if (!active) return;
        unawaited(cancelRecording());
        _onRecorderError(error);
      },
    );
    _platformStoppedSub = _recorder.stoppedEvents.listen(
      (AudioCaptureStop stop) {
        if (_disposed || _session != session) return;
        if (stop.error != null && stop.error!.isNotEmpty) {
          _onRecorderError(StateError(stop.error!));
        } else if (stop.reason == 'error') {
          _onRecorderError(StateError('recorder stopped with an error'));
        }
        final active = _state == VoiceRecordState.arming ||
            _state == VoiceRecordState.holding ||
            _state == VoiceRecordState.locked ||
            _state == VoiceRecordState.paused ||
            _state == VoiceRecordState.limitReached;
        if (active) unawaited(cancelRecording());
      },
      onError: (Object error, StackTrace stack) {
        if (_disposed || _session != session) return;
        final active = _state == VoiceRecordState.arming ||
            _state == VoiceRecordState.holding ||
            _state == VoiceRecordState.locked ||
            _state == VoiceRecordState.paused;
        if (!active) return;
        unawaited(cancelRecording());
        _onRecorderError(error);
      },
    );
  }

  /// إلغاء الاشتراكين **من غير انتظار**.
  ///
  /// `await subscription.cancel()` على بثّ متزامن ما بيرجعش في بيئة التست
  /// (faketime/zone)، و`_releaseRecorder` كان مستنيه — فمسار الإلغاء كله
  /// كان بيقف عند `canceled`، ومسار الإرسال عند `finalizing`، ونداء الخطأ
  /// ما كانش بيوصل أبدًا. في الإنتاج الحقيقي النداء عادة بيرجع فورًا، بس
  /// أي تعليق فيه بيسيب فقاعة الصوت عالقة على الشاشة — والتخلّص من
  /// الاشتراكين مش محتاج انتظار أصلًا: بنفصل المراجع فورًا فمافيش حدث
  /// جديد بيتسلّم، والإلغاء نفسه بيتنفّذ في الخلفية.
  void _cancelPlatformListeners() {
    final StreamSubscription<AudioCaptureState>? stateSub = _platformStateSub;
    final StreamSubscription<AudioCaptureStop>? stoppedSub = _platformStoppedSub;
    _platformStateSub = null;
    _platformStoppedSub = null;
    if (stateSub != null) {
      unawaited(stateSub.cancel().catchError((Object _) {}));
    }
    if (stoppedSub != null) {
      unawaited(stoppedSub.cancel().catchError((Object _) {}));
    }
  }

  Future<void> _safeCancelRecorder() async {
    try {
      await _recorder.cancel();
    } catch (_) {
      // الإلغاء مش حرج: المهم إن الماكينة ترجع لحالة نظيفة.
    }
  }

  Future<void> _releaseRecorder({bool cancel = false}) {
    final Future<void>? pending = _releaseFuture;
    if (pending != null) return pending;
    final Future<void> release = _releaseRecorderInternal(cancel: cancel);
    _releaseFuture = release;
    return release.whenComplete(() {
      if (identical(_releaseFuture, release)) _releaseFuture = null;
    });
  }

  Future<void> _releaseRecorderInternal({required bool cancel}) async {
    _cancelPlatformListeners();
    if (cancel) await _safeCancelRecorder();
    try {
      await _recorder.dispose();
    } catch (_) {
      // نحاول الإلغاء ونحرر القناة حتى لو المكتبة فشلت في خطوة.
    }
  }

  Future<void> _deleteTempFile(String? path) async {
    if (path == null) return;
    try {
      await _fileStore.delete(path);
    } catch (_) {
      // ملف مؤقت مش قادر يتمسح: التنظيف الدوري بيتصرف فيه.
    }
  }

  void _resetToIdle() {
    _session++;
    _localPauseEventTimer?.cancel();
    _localPauseEventTimer = null;
    _localPauseInFlight = false;
    _armTimer?.cancel();
    _sampleTimer?.cancel();
    _elapsedWatch
      ..stop()
      ..reset();
    _origin = null;
    _axis = VoiceDragAxis.none;
    _activeLocalId = null;
    _activePath = null;
    _samplingInFlight = false;
    if (!_disposed) {
      elapsed.value = Duration.zero;
      cancelProgress.value = 0.0;
      lockProgress.value = 0.0;
      waveform.reset();
      _setState(VoiceRecordState.idle);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _session++;
    _localPauseEventTimer?.cancel();
    _localPauseEventTimer = null;
    _armTimer?.cancel();
    _sampleTimer?.cancel();
    unawaited(_releaseRecorder(cancel: true));
    // `cancel` بيوقف التسجيل ويسيب الملف المؤقت على القرص، و
    // `_resetToIdle` بتنسى المسار — فكان بيفضل ملف صوت يتيم في مجلد
    // المؤقت كل ما الشات يتقفل والتسجيل شغال.
    final String? leftover = _activePath;
    _activePath = null;
    unawaited(_deleteTempFile(leftover));
    elapsed.dispose();
    cancelProgress.dispose();
    lockProgress.dispose();
    waveform.dispose();
    super.dispose();
  }
}
