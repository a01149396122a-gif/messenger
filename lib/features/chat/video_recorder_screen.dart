import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';

import '../../data/crash_reporting.dart';
import '../../theme/tokens.dart';
import 'camera_controls.dart';
import '../../core/timeouts.dart';

/// نتيجة التسجيل: الملف ومدة التسجيل.
class RecordedVideo {
  const RecordedVideo({required this.file, required this.duration});

  final File file;
  final Duration duration;
}

/// حد التسجيل — ٦٠ ثانية زي واتساب (و-٣).
const Duration kMaxVideoRecording = Timeouts.maxVideoRecording;

/// كاميرا داخل التطبيق بتسجّل فيديو: معاينة حية، ضغط مطوّل يسجّل، سحب
/// لأعلى يقفل التسجيل، مؤقت، وحد أقصى ٦٠ ثانية.
///
/// ليه مش كاميرا النظام؟ كاميرا النظام بتفتح تطبيق تاني وبترجّع ملف، فمفيش
/// تحكّم في المدة ولا في القفل ولا شكل واتساب. الحزمة `camera` بتدي معاينة
/// داخل التطبيق على أندرويد/آيفون، والويب بيفضل على `getUserMedia` بتاع
/// الشات (`camera_capture_web.dart`) لأن الحزمة مش بتغطي تسجيل المتصفحات.
///
/// بترجّع `null` لو المستخدم قفل، أو `RecordedVideo` لو سجّل. اللي بيستدعي
/// بيحوّلها لـ`PickedMedia` ويرفعها بنفس مسار فيديو الشات (مصغّرة + مدة).
/// للاختبارات: بديل لفتح شاشة التسجيل. `null` = المسار الحقيقي.
///
/// مسار التسجيل جوه التطبيق هو المسار الأساسي (حزمة camera + مهلة
/// ٦٠ ثانية)، ومستحيل يتغطى في تست widget من غير حزمة كاميرا حقيقية.
/// الحقن هنا بيسيب المسار الحقيقي زي ما هو لما يبقى null.
@visibleForTesting
Future<RecordedVideo?> Function(BuildContext context)? debugRecordVideo;

/// للاختبارات: بدل ما نسأل المنصة عن الكاميرات. null = المسار الحقيقي.
@visibleForTesting
Future<List<CameraDescription>> Function()? debugAvailableCameras;

Future<RecordedVideo?> recordVideo(BuildContext context) {
  final Future<RecordedVideo?> Function(BuildContext)? hook = debugRecordVideo;
  if (hook != null) return hook(context);
  return Navigator.of(context).push<RecordedVideo>(
    MaterialPageRoute<RecordedVideo>(
      fullscreenDialog: true,
      builder: (_) => const VideoRecorderScreen(),
    ),
  );
}

/// الكاميرات المتاحة، أو قائمة فاضية لو الحزمة مش مدعومة على المنصة.
Future<List<CameraDescription>> availableRecordingCameras() async {
  final Future<List<CameraDescription>> Function()? hook = debugAvailableCameras;
  if (hook != null) return hook();
  try {
    return await availableCameras();
  } catch (error, stack) {
    if (error is! CameraException) {
      CrashReporting.record(error, stack, reason: 'camera.availableCameras');
    }
    return const <CameraDescription>[];
  }
}

class VideoRecorderScreen extends StatefulWidget {
  const VideoRecorderScreen({super.key, this.cameras});

  /// للاختبارات: كاميرات جاهزة بدل ما نسأل المنصة.
  final List<CameraDescription>? cameras;

  @override
  State<VideoRecorderScreen> createState() => _VideoRecorderScreenState();
}

class _VideoRecorderScreenState extends State<VideoRecorderScreen> {
  CameraController? _controller;
  List<CameraDescription> _cameras = const <CameraDescription>[];
  int _index = 0;

  bool _starting = true;
  bool _recording = false;
  bool _locked = false;
  bool _busy = false;
  String? _error;
  int _seconds = 0;
  Timer? _timer;
  DateTime? _startedAt;

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  @override
  void dispose() {
    _timer?.cancel();
    final CameraController? controller = _controller;
    _controller = null;
    if (controller != null) {
      // الإيقاف قبل التخلص: التسجيل الشغّال بيمنع dispose من غير ما يقف.
      unawaited(controller.dispose().catchError((Object _) {}));
    }
    super.dispose();
  }

  Future<void> _boot() async {
    final List<CameraDescription> cameras =
        widget.cameras ?? await availableRecordingCameras();
    if (!mounted) return;
    if (cameras.isEmpty) {
      setState(() {
        _starting = false;
        _error = 'مفيش كاميرا متاحة على الجهاز';
      });
      return;
    }
    _cameras = cameras;
    // العدسة الخلفية أولاً — زي واتساب.
    final int back = cameras.indexWhere(
      (CameraDescription c) => c.lensDirection == CameraLensDirection.back,
    );
    _index = back < 0 ? 0 : back;
    await _openCurrent();
  }

  Future<void> _openCurrent() async {
    final CameraController? previous = _controller;
    _controller = null;
    if (previous != null) {
      try {
        await previous.dispose();
      } catch (_) {
        // مفيش حاجة نعملها: الكاميرا القديمة بتتقفل مع الجلسة.
      }
    }
    if (!mounted) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    final CameraController controller = CameraController(
      _cameras[_index],
      ResolutionPreset.high,
      enableAudio: true,
    );
    try {
      await controller.initialize();
    } on CameraException {
      // ميكروفون مقفول: بنسجّل من غير صوت بدل ما الشاشة تفشل كلها.
      try {
        await controller.dispose();
      } catch (_) {
        // تجاهل: بنعمل كنترولر جديد تحت.
      }
      final CameraController silent = CameraController(
        _cameras[_index],
        ResolutionPreset.high,
        enableAudio: false,
      );
      try {
        await silent.initialize();
        if (!mounted) return;
        setState(() {
          _controller = silent;
          _starting = false;
        });
        return;
      } catch (error, stack) {
        if (!mounted) return;
        if (error is! CameraException) {
          CrashReporting.record(error, stack, reason: 'camera.init');
        }
        setState(() {
          _starting = false;
          _error = 'مش قادر أفتح الكاميرا';
        });
        return;
      }
    } catch (error, stack) {
      if (!mounted) return;
      if (error is! CameraException) {
        CrashReporting.record(error, stack, reason: 'camera.init');
      }
      setState(() {
        _starting = false;
        _error = 'مش قادر أفتح الكاميرا';
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _controller = controller;
      _starting = false;
    });
  }

  /// تبديل العدسة: خلفية ↔ أمامية.
  ///
  /// لو العدسة التانية مش راضية تفتح (مشغولة من تطبيق تاني، أو الجهاز
  /// بيسيب الأولى بعد لحظة)، بنرجع العدسة اللي كانت والمعاينة ترجع حية.
  /// قبل كده كان `_index` بيفضل على العدسة اللي فشلت، فالمعاينة تروح
  /// لشاشة خطأ والزرار يبان كأنه «باظ» — وده اللي عبدالله بلّغ عنه:
  /// «الزرار مش شغال». شاشة الخطأ فضلت احتياط أخير لو حتى القديمة مش
  /// راضية تفتح. والزرار نفسه مبيختفيش في أي حالة.
  Future<void> _switchCamera() async {
    if (_busy || _recording || _cameras.length < 2) return;
    final int previous = _index;
    setState(() => _busy = true);
    _index = (_index + 1) % _cameras.length;
    await _openCurrent();
    if (!mounted) return;
    if (_controller == null) {
      _index = previous;
      await _openCurrent();
      if (!mounted) return;
      if (_controller != null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('مش قادر أبدّل الكاميرا')),
        );
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
  }

  Future<void> _startRecording() async {
    final CameraController? controller = _controller;
    if (controller == null || _recording || _busy) return;
    if (!controller.value.isInitialized) return;
    setState(() => _busy = true);
    try {
      await controller.startVideoRecording();
    } catch (error, stack) {
      if (!mounted) return;
      if (error is! CameraException) {
        CrashReporting.record(error, stack, reason: 'camera.startRecording');
      }
      setState(() {
        _busy = false;
        _error = 'مش قادر أبدأ التسجيل';
      });
      return;
    }
    if (!mounted) return;
    _startedAt = DateTime.now();
    _seconds = 0;
    _timer?.cancel();
    _timer = Timer.periodic(Timeouts.recordingTick, (Timer timer) {
      if (!mounted) return;
      setState(() => _seconds++);
      if (_seconds >= kMaxVideoRecording.inSeconds) {
        unawaited(_stopRecording());
      }
    });
    setState(() {
      _recording = true;
      _busy = false;
    });
  }

  Future<void> _stopRecording() async {
    final CameraController? controller = _controller;
    if (controller == null || !_recording) return;
    _timer?.cancel();
    _timer = null;
    setState(() {
      _recording = false;
      _locked = false;
      _busy = true;
    });
    XFile? file;
    try {
      file = await controller.stopVideoRecording();
    } catch (error, stack) {
      if (error is! CameraException) {
        CrashReporting.record(error, stack, reason: 'camera.stopRecording');
      }
    }
    final DateTime? started = _startedAt;
    _startedAt = null;
    if (!mounted) return;
    setState(() => _busy = false);
    if (file == null) {
      setState(() => _error = 'التسجيل مافيش منه ملف — جرّب تاني');
      return;
    }
    final Duration duration = started == null
        ? Duration(seconds: _seconds)
        : DateTime.now().difference(started);
    Navigator.of(context).pop<RecordedVideo>(
      RecordedVideo(file: File(file.path), duration: duration),
    );
  }

  /// «00:07» — المؤقت بنفس شكل واتساب.
  String get _timerLabel {
    final int total = _seconds.clamp(0, kMaxVideoRecording.inSeconds);
    final String mm = (total ~/ 60).toString().padLeft(2, '0');
    final String ss = (total % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final CameraController? controller = _controller;
    return Scaffold(
      backgroundColor: context.colors.mediaCanvas,
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: _starting
                  ? const Center(child: CircularProgressIndicator())
                  : controller == null || !controller.value.isInitialized
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(Space.u24),
                            child: Text(
                              _error ?? 'مش قادر أفتح الكاميرا',
                              textAlign: TextAlign.center,
                              style: context.typography.body.copyWith(
                                color: context.colors.onMedia,
                              ),
                            ),
                          ),
                        )
                      : Center(child: CameraPreview(controller)),
            ),
            CameraOverlayButtons(
              showSwitch: _cameras.length > 1,
              switching: _busy && !_recording,
              switchEnabled: !_recording,
              onSwitch: () => unawaited(_switchCamera()),
              onClose: () => Navigator.of(context).maybePop(),
            ),
            if (_recording)
              PositionedDirectional(
                top: Space.u12,
                start: 0,
                end: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: Space.u12,
                      vertical: Space.u6,
                    ),
                    decoration: BoxDecoration(
                      color: context.colors.mediaScrim,
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.circle,
                            size: Sizes.tickIconState,
                            color: context.colors.dangerOnMedia),
                        const SizedBox(width: Space.u6),
                        Text(
                          _timerLabel,
                          style: context.typography.meta.copyWith(
                            color: context.colors.onMedia,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_error != null && controller != null)
              PositionedDirectional(
                bottom: Space.u120,
                start: Space.u16,
                end: Space.u16,
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: context.typography.caption.copyWith(
                    color: context.colors.dangerOnMedia,
                  ),
                ),
              ),
            PositionedDirectional(
              bottom: Space.u32,
              start: 0,
              end: 0,
              child: _shutter(context),
            ),
          ],
        ),
      ),
    );
  }

  /// زرار التسجيل: ضغط مطوّل يسجّل ويفلت يوقف، والسحب لأعلى (أو ضغطة على
  /// القفل) بيخلّي التسجيل مكمّل من غير ما تفضل ماسك.
  Widget _shutter(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (_recording && !_locked)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: Space.u12),
            child: TextButton.icon(
              key: const ValueKey<String>('video-record-lock'),
              onPressed: () => setState(() => _locked = true),
              icon: Icon(Icons.lock_outline,
                  size: Sizes.iconSm, color: context.colors.onMedia),
              label: Text(
                'اقفل التسجيل',
                style: context.typography.meta.copyWith(
                  color: context.colors.onMedia,
                ),
              ),
            ),
          ),
        GestureDetector(
          key: const ValueKey<String>('video-record-shutter'),
          onLongPressStart: (_) => unawaited(_startRecording()),
          onLongPressEnd: (_) {
            if (!_locked) unawaited(_stopRecording());
          },
          onTap: () {
            // مسك وفلت بسرعة بيوصّل هنا (ضغطة) — بنسجّل من غير قفل.
            if (_locked) {
              unawaited(_stopRecording());
            } else if (!_recording) {
              unawaited(_startRecording());
            }
          },
          child: Container(
            width: Sizes.iconHero + Space.u16,
            height: Sizes.iconHero + Space.u16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _recording
                  ? context.colors.danger
                  : context.colors.onMedia,
              border: Border.all(
                color: context.colors.onMediaBorder,
                width: Space.u4,
              ),
            ),
            child: Icon(
              _locked
                  ? Icons.stop
                  : _recording
                      ? Icons.fiber_manual_record
                      : Icons.videocam,
              size: Sizes.iconXl,
              color: _recording
                  ? context.colors.onMedia
                  : context.colors.mediaCanvas,
            ),
          ),
        ),
      ],
    );
  }
}
