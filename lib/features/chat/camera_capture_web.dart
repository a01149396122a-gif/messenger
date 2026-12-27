import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../../data/crash_reporting.dart';
import '../../data/media_service.dart';
import '../../data/offline_error.dart';
import '../../data/video_media.dart';
import '../../theme/tokens.dart';
import 'camera_controls.dart';

/// كاميرا الويب: `getUserMedia` + معاينة live + التقاط صورة، أو تسجيل فيديو.
///
/// ليه مش `image_picker`؟ على الويب مالوش كاميرا خالص — بيرجع null من غير
/// أي واجهة، فالمستخدم كان بيدوس «تصوير» والشيت بيقفل من غير أي حاجة.
///
/// ليه مش `camera` بلجن؟ البلجن بيحتاج بناء أصلي وإعدادات لكل منصة،
/// و`getUserMedia` هو نفس اللي بيستخدمه المتصفح تحت أي حال.
Future<PickedMedia?> captureFromCamera(
  BuildContext context, {
  required bool video,
}) {
  return showDialog<PickedMedia>(
    context: context,
    barrierColor: context.colors.scrim,
    useSafeArea: false,
    builder: (_) => _CameraDialog(video: video),
  );
}

/// حالات الشاشة — كل واحدة ليها نص مختلف، مفيش رسالة عامة مبهمة.
enum _Stage { starting, ready, denied, blocked, noDevice, unsupported, failed }

class _CameraDialog extends StatefulWidget {
  const _CameraDialog({required this.video});

  final bool video;

  @override
  State<_CameraDialog> createState() => _CameraDialogState();
}

class _CameraDialogState extends State<_CameraDialog> {
  /// كل معاينة محتاجة نوع view فريد، وإلا المتصفح بيعيد استخدام القديمة.
  static int _viewSeq = 0;
  final String _viewType = 'camera-preview-${_viewSeq++}';

  /// قيم `facingMode` في المتصفح: عدسة خلفية وعدسة أمامية.
  static const String _backCamera = 'environment';
  static const String _frontCamera = 'user';

  _Stage _stage = _Stage.starting;
  web.MediaStream? _stream;
  web.HTMLVideoElement? _preview;
  web.MediaRecorder? _recorder;
  final List<web.Blob> _chunks = <web.Blob>[];
  String _recordMime = '';
  bool _recording = false;
  bool _busy = false;

  /// العدسة المفتوحة دلوقتي. الافتراضي خلفية زي واتساب.
  String _facing = _backCamera;

  /// هل فيه عدسة تانية نبدّل لها؟ بيتحدد من المتصفح نفسه بعد ما الكاميرا
  /// تفتح — لو مفيش، الزرار مبيظهرش خالص (زرار ميّت أسوأ من مفيش زرار).
  bool _canSwitch = false;

  /// التبديل جاري — بيمنع الضغط المكرر وبيلفّ الأيقونة على مؤشر.
  bool _switching = false;

  /// رسالة قصيرة فوق المعاينة (زي «مش قادر أبدّل الكاميرا»).
  ///
  /// الفشل الصامت هو اللي كان بيخلي الزرار يبان ميّت أو يختفي؛ الرسالة
  /// دي بتقول للمستخدم إن المحاولة فشلت والزرار لسه في مكانه.
  String? _notice;
  Timer? _noticeTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    // التسجيل الشغّال لازم يقف قبل ما الودجت تتشال: `_stopTracks` لوحدها
    // بتقفل الكاميرا وبس، والـrecorder كان بيفضل شغّال والملف يضيع.
    final recorder = _recorder;
    _recorder = null;
    _recording = false;
    if (recorder != null) {
      try {
        recorder.stop();
      } catch (_) {
        // الـrecorder ممكن يكون خلص خلاص.
      }
    }
    _stopTracks();
    super.dispose();
  }

  /// رسالة قصيرة فوق المعاينة بتختفي لوحدها بعد ٢.٥ ثانية.
  void _showNotice(String text) {
    _noticeTimer?.cancel();
    setState(() => _notice = text);
    _noticeTimer = Timer(const Duration(milliseconds: 2500), () {
      if (!mounted) return;
      setState(() => _notice = null);
    });
  }

  void _stopTracks() {
    final stream = _stream;
    _stream = null;
    if (stream == null) return;
    try {
      for (final track in stream.getTracks().toDart) {
        track.stop();
      }
    } catch (_) {}
  }

  /// هل المتصفح فيه `navigator.mediaDevices`؟
  ///
  /// في سياق غير آمن (http) الخاصية مش موجودة أصلًا — وساعتها لازم رسالة
  /// «المتصفح مش بيدعم»، مش «الإذن مرفوض».
  bool get _hasCameraApi {
    try {
      final navigator = web.window.navigator as JSObject;
      final devices = navigator.getProperty<JSObject?>('mediaDevices'.toJS);
      return devices != null && !devices.isUndefinedOrNull;
    } catch (_) {
      return false;
    }
  }

  /// حالة إذن الكاميرا من المتصفح نفسه: granted / prompt / denied.
  ///
  /// مهمة عشان نفرّق بين «المتصفح مستعد يسأل» و«الإذن مرفوض فعلًا»: لو
  /// الحالة prompt بنطلب الإذن (getUserMedia هي اللي بتفتح السؤال)، ولو
  /// denied بنشرح الخطوات على طول من غير ما نطلب.
  /// null = المتصفح مش بيدعم السؤال (فايرفوكس مثلًا) → بنطلب ونشوف.
  Future<String?> _permissionState() async {
    try {
      final descriptor =
          <String, Object?>{'name': 'camera'}.jsify()! as JSObject;
      final status = await web.window.navigator.permissions
          .query(descriptor)
          .toDart;
      return status.state;
    } catch (_) {
      return null;
    }
  }

  Future<void> _start() async {
    if (!mounted) return;
    setState(() {
      _stage = _Stage.starting;
      _busy = false;
    });
    if (!_hasCameraApi) {
      setState(() => _stage = _Stage.unsupported);
      return;
    }
    // الإذن مرفوض فعلًا؟ ساعتها بس بنقول «مرفوض». أي حالة تانية (prompt
    // أو granted أو مش معروفة) معناها إن getUserMedia لازم تتندى.
    final state = await _permissionState();
    if (!mounted) return;
    if (state == 'denied') {
      setState(() => _stage = _Stage.denied);
      return;
    }
    _stopTracks();
    try {
      final stream = await web.window.navigator.mediaDevices
          .getUserMedia(
            web.MediaStreamConstraints(
              // الكاميرا الخلفية هي الافتراضي — نفس سلوك واتساب.
              // من غير القيد ده المتصفح بياخد «الكاميرا الافتراضية» بتاعة
              // الجهاز، واللي على أغلب موبايلات أندرويد هي الأمامية،
              // فالشات كان بيفتح على وش المستخدم.
              // `ideal` مش `exact` مقصود: لابتوب مفيهوش عدسة خلفية كان
              // هيرمي OverconstrainedError بدل ما يفتح الكاميرا المتاحة.
              video: <String, Object?>{
                'facingMode': <String, Object?>{'ideal': _backCamera},
              }.jsify()!,
              // الصوت مش محتاجينه للصورة، وللفيديو بنسيبه كمان: الصوت
              // بيطلب إذن ميك إضافي ويعقّد التسجيل.
              audio: false.toJS,
            ),
          )
          .toDart;
      final element = web.document.createElement('video') as web.HTMLVideoElement
        ..autoplay = true
        ..muted = true
        ..setAttribute('playsinline', 'true')
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = 'contain';
      element.srcObject = stream;
      ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) => element);
      if (!mounted) {
        _stopStreamTracks(stream);
        return;
      }
      // اتجاه العدسة الفعلي: المتصفح مش ملزم يرضّي `ideal`، فبنقرا اللي
      // فتحه فعلًا بدل ما نفترض. وزرار التبديل بيظهر بس لو فيه عدسة تانية.
      final videoTrack = _videoTrack(stream);
      final facing = _trackFacing(videoTrack);
      final canSwitch = await _canSwitchCamera();
      if (!mounted) {
        _stopStreamTracks(stream);
        return;
      }
      setState(() {
        _stream = stream;
        _preview = element;
        _facing = facing ?? _backCamera;
        _canSwitch = canSwitch;
        _stage = _Stage.ready;
      });
      _mirrorPreview();
    } catch (error) {
      final name = _errorName(error);
      final text = _errorText(error);
      // سجل تشخيصي: من غيره «الإذن مرفوض» مش بتقول سببها الحقيقي.
      debugPrint('camera getUserMedia failed: $name — $text');
      if (!mounted) return;
      setState(() {
        _stage = switch (name) {
          'NotAllowedError' || 'SecurityError' => _looksBlocked(text)
              ? _Stage.blocked
              : _Stage.denied,
          'NotFoundError' || 'OverconstrainedError' || 'NotReadableError' =>
            _Stage.noDevice,
          _ => _Stage.failed,
        };
      });
    }
  }

  /// إيقاف كل مسارات ستريم (صوت/فيديو) — بعد إغلاق الحوار أو لما نستبدله
  /// بستريم تاني. من غيرها الكاميرا بتفضل مفتوحة والمؤشر الجانبي بيفضل مولّع.
  static void _stopStreamTracks(web.MediaStream stream) {
    try {
      for (final track in stream.getTracks().toDart) {
        track.stop();
      }
    } catch (error) {
      // مسار مقفول خلاص بيرمي على بعض المتصفحات — مفيش حاجة نعملها.
      debugPrint('camera stopTracks failed: $error');
    }
  }

  /// مسار الفيديو في الستريم (الصوت مش مطلوب أصلًا هنا).
  static web.MediaStreamTrack? _videoTrack(web.MediaStream? stream) {
    if (stream == null) return null;
    try {
      final tracks = stream.getVideoTracks().toDart;
      return tracks.isEmpty ? null : tracks.first;
    } catch (error) {
      debugPrint('camera getVideoTracks failed: $error');
      return null;
    }
  }

  /// اتجاه العدسة الفعلي من إعدادات المسار: `user` أو `environment`.
  ///
  /// null معناها إن المتصفح مش بيقول (لابتوب/كاميرا ويب عادية) — بنسيب
  /// العدسة الحالية زي ما هي بدل ما نفترض اتجاه.
  static String? _trackFacing(web.MediaStreamTrack? track) {
    if (track == null) return null;
    try {
      final settings = track.getSettings() as JSObject;
      final value =
          settings.getProperty<JSString?>('facingMode'.toJS)?.toDart;
      return (value == null || value.isEmpty) ? null : value;
    } catch (error) {
      debugPrint('camera getSettings failed: $error');
      return null;
    }
  }

  /// هل فيه عدسة تانية نبدّل لها؟
  ///
  /// المصدر هو عدد كاميرات الجهاز: أكتر من واحدة = فيه تبديل. مش بنسأل
  /// قدرات المسار لأنها بتوصف العدسة الحالية بس (`facingMode` بيرجّع
  /// اتجاه واحد)، فمش هتقول أبدًا إن فيه اتجاه تاني متاح.
  Future<bool> _canSwitchCamera() async {
    try {
      final devices =
          (await web.window.navigator.mediaDevices.enumerateDevices().toDart)
              .toDart;
      var cameras = 0;
      for (final device in devices) {
        if (device.kind == 'videoinput') cameras++;
      }
      return cameras > 1;
    } catch (error) {
      debugPrint('camera enumerateDevices failed: $error');
      return false;
    }
  }

  /// معاينة الكاميرا الأمامية معكوسة زي المراية — نفس واتساب.
  ///
  /// الرسم على الكانفس بياخد الفيديو نفسه مش الشاشة، فالصورة اللي تتبعت
  /// مش معكوسة (ده الصح: النص في الصورة يفضل مقروء).
  void _mirrorPreview() {
    final element = _preview;
    if (element == null) return;
    element.style.transform = _facing == _frontCamera ? 'scaleX(-1)' : 'none';
  }

  /// تبديل العدسة: خلفية ↔ أمامية.
  ///
  /// الترتيب هنا هو الإصلاح نفسه. قبل كده كنا بنطلب ستريم العدسة التانية
  /// والكاميرا الأولى لسه ماسكة الجهاز، وأندرويد بيرفض الطلب
  /// (`NotReadableError`) — فالعدسة مابتتبدّلش، والفشل ده كان بيتفسّر على
  /// إنه «الجهاز مش فيه عدسة تانية» فيتشال الزرار. يعني: بتدوس على الزرار،
  /// مايحصلش تبديل، والزرار يختفي.
  ///
  /// دلوقتي: (١) `applyConstraints` على نفس المسار — أسرع ومش بيقطع
  /// المعاينة، وبنأكد إن الاتجاه اتغيّر فعلًا. (٢) لو مش شغال، بنقفل القديم
  /// الأول وبعدها بنطلب العدسة التانية بـ`exact`، وبمحاولة تانية بعد وقفة
  /// قصيرة لأن أندرويد بيسيب العدسة بعد لحظة. (٣) لو فشل، بنرجّع العدسة
  /// القديمة عشان المعاينة مايفضلش ميتة، وبنقول للمستخدم — والزرار بيفضل
  /// في مكانه عشان يجرّب تاني.
  Future<void> _switchCamera() async {
    if (_switching || _recording || _busy) return;
    final previous = _facing;
    final next = previous == _backCamera ? _frontCamera : _backCamera;
    setState(() => _switching = true);
    try {
      if (await _switchInPlace(next)) return;
      final element = _preview;
      if (element == null) return;
      final switched =
          await _switchStream(element, next: next, previous: previous);
      // فشل التبديل والكاميرا رجعت زي ما كانت: رسالة قصيرة والزرار في
      // مكانه. لو الكاميرا نفسها وقعت، `_switchStream` بتكون حطّت شاشة
      // الخطأ اللي فيها «جرّب تاني»، فمفيش داعي لرسالة فوقيها.
      if (!switched && mounted && _stage == _Stage.ready) {
        _showNotice('مش قادر أبدّل الكاميرا');
      }
    } finally {
      // الزرار لازم يرجع من «بيبدّل» لأي حالة كانت، وإلا يفضل لافف للأبد.
      if (mounted) setState(() => _switching = false);
    }
  }

  /// تبديل على نفس المسار بـ`applyConstraints`.
  ///
  /// بيرجع true بس لو `settings.facingMode` اتغيّر فعلًا: كذا متصفح بيقبل
  /// النداء ويفضل على نفس العدسة من غير أي خطأ، والتأكيد هو الفرق بين
  /// «اتبدّلت» و«الزرار اتداس وملوش أثر».
  Future<bool> _switchInPlace(String next) async {
    final track = _videoTrack(_stream);
    if (track == null) return false;
    try {
      await track
          .applyConstraints(web.MediaTrackConstraints(
            facingMode: <String, Object?>{'exact': next}.jsify()!,
          ))
          .toDart;
    } catch (error) {
      debugPrint('camera switch applyConstraints failed: ${_errorName(error)}');
      return false;
    }
    if (_trackFacing(track) != next) return false;
    if (!mounted) return true;
    setState(() => _facing = next);
    _mirrorPreview();
    return true;
  }

  /// استبدال الستريم بستريم العدسة التانية على نفس عنصر الفيديو
  /// (تسجيل view factory تاني بنفس الاسم بيرمي، فبنعيد استخدام العنصر).
  ///
  /// بيرجع true لو العدسة اتغيّرت فعلًا. لو فشل، بيرجّع العدسة القديمة
  /// وبيرجع false — ومش بيلمس `_canSwitch`، فالزرار مبيختفيش عشان محاولة
  /// فشلت.
  Future<bool> _switchStream(
    web.HTMLVideoElement element, {
    required String next,
    required String previous,
  }) async {
    // القديم لازم يتقفل قبل الطلب — أندرويد بيرفض يفتح عدسة وجهازها مشغول.
    _stopTracks();
    final opened = await _openStreamRetrying(next, exact: true);
    if (opened != null) {
      if (!mounted) {
        _stopStreamTracks(opened);
        return false;
      }
      element.srcObject = opened;
      setState(() {
        _stream = opened;
        _facing = _trackFacing(_videoTrack(opened)) ?? next;
      });
      _mirrorPreview();
      return true;
    }
    // فشل التبديل: المعاينة مينفعش تفضل سوداء — بنرجّع العدسة اللي كانت.
    final restored = await _openStreamRetrying(previous, exact: false);
    if (restored == null) {
      // الكاميرا نفسها وقعت (مش العدسة التانية): شاشة خطأ بزرار «جرّب تاني»
      // أصدق من معاينة سوداء وواجهة شغالة.
      if (mounted) setState(() => _stage = _Stage.failed);
      return false;
    }
    if (!mounted) {
      _stopStreamTracks(restored);
      return false;
    }
    element.srcObject = restored;
    setState(() {
      _stream = restored;
      _facing = _trackFacing(_videoTrack(restored)) ?? previous;
    });
    _mirrorPreview();
    return false;
  }

  /// فتح ستريم لعدسة معيّنة، بمحاولة تانية بعد وقفة قصيرة.
  ///
  /// الوقفة مش تزويق: بعد `track.stop()` أندرويد بيسيب الكاميرا بعد لحظة،
  /// والطلب الفوري بيرجع `NotReadableError` على أجهزة كتير.
  Future<web.MediaStream?> _openStreamRetrying(
    String facing, {
    required bool exact,
  }) async {
    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        return await _openStream(facing, exact: exact);
      } catch (error) {
        debugPrint(
          'camera switch getUserMedia failed '
          '($attempt/2, $facing): ${_errorName(error)}',
        );
        if (attempt == 1) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          if (!mounted) return null;
        }
      }
    }
    return null;
  }

  /// طلب ستريم كاميرا واحد. `exact` بيجبر العدسة (التبديل)، و`ideal`
  /// بيسمح للمتصفح يختار أقرب حاجة (الرجوع للعدسة القديمة).
  Future<web.MediaStream> _openStream(
    String facing, {
    required bool exact,
  }) {
    return web.window.navigator.mediaDevices
        .getUserMedia(
          web.MediaStreamConstraints(
            video: <String, Object?>{
              'facingMode': <String, Object?>{exact ? 'exact' : 'ideal': facing},
            }.jsify()!,
            audio: false.toJS,
          ),
        )
        .toDart;
  }

  /// التقاط صورة: رسم فريم المعاينة على canvas وتحويله JPEG.
  Future<void> _capturePhoto() async {
    final element = _preview;
    if (element == null || _busy) return;
    setState(() => _busy = true);
    try {
      final width = element.videoWidth;
      final height = element.videoHeight;
      if (width <= 0 || height <= 0) {
        setState(() {
          _busy = false;
          _stage = _Stage.failed;
        });
        return;
      }
      final canvas = web.document.createElement('canvas') as web.HTMLCanvasElement
        ..width = width
        ..height = height;
      final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
      if (ctx == null) throw StateError('no 2d context');
      ctx.drawImage(element, 0, 0);
      // toDataURL أبسط من toBlob (اللي بيمشي بـcallback) ومفيش فرق في
      // النتيجة على فريم واحد.
      final dataUrl = canvas.toDataURL('image/jpeg', 0.92.toJS);
      final bytes = base64Decode(dataUrl.split(',').last);
      if (!mounted) return;
      Navigator.of(context).pop(PickedMedia.fromBytes(
        bytes: Uint8List.fromList(bytes),
        name: 'صورة_${DateTime.now().millisecondsSinceEpoch}.jpg',
        mime: 'image/jpeg',
        isImage: true,
        width: width,
        height: height,
      ));
    } catch (error, stack) {
      // فشل التقاط الصورة: المستخدم شايف «فشل»، والسجل لازم يقول ليه
      // (قيود المتصفح، صلاحية، كانفس فاضي).
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'cameraWeb.capturePhoto');
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _stage = _Stage.failed;
      });
    }
  }

  /// صيغة تسجيل الفيديو المدعومة في المتصفح ده.
  ///
  /// mp4 لو المتصفح بيسجله (سفاري)، وإلا webm — والباكيت بيقبل الاتنين
  /// (media-upload-url بيسمح video/webm بنفس حد ال١٥٠ ميجا).
  static String? _videoMime() {
    for (final mime in const <String>[
      'video/mp4',
      'video/webm;codecs=vp9',
      'video/webm',
    ]) {
      try {
        if (web.MediaRecorder.isTypeSupported(mime)) return mime;
      } catch (_) {}
    }
    return null;
  }

  Future<void> _startRecording() async {
    final stream = _stream;
    if (stream == null || _recording) return;
    final mime = _videoMime();
    if (mime == null) {
      setState(() => _stage = _Stage.unsupported);
      return;
    }
    try {
      final recorder = web.MediaRecorder(
        stream,
        web.MediaRecorderOptions(mimeType: mime),
      );
      _chunks.clear();
      recorder.ondataavailable = ((web.BlobEvent event) {
        if (event.data.size > 0) _chunks.add(event.data);
      }).toJS;
      recorder.start();
      setState(() {
        _recorder = recorder;
        _recordMime = mime;
        _recording = true;
      });
    } catch (error, stack) {
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'cameraWeb.startRecording');
      }
      setState(() => _stage = _Stage.failed);
    }
  }

  Future<void> _stopRecording() async {
    final recorder = _recorder;
    if (recorder == null) return;
    setState(() {
      _recording = false;
      _busy = true;
    });
    final stopped = Completer<void>();
    recorder.onstop = ((web.Event _) {
      if (!stopped.isCompleted) stopped.complete();
    }).toJS;
    try {
      recorder.stop();
    } catch (_) {
      if (!stopped.isCompleted) stopped.complete();
    }
    try {
      await stopped.future
          .timeout(const Duration(seconds: 10)); // design-lint: ok (مهلة، مش حركة)
    } catch (error, stack) {
      // مهلة/فشل في إيقاف المسجّل: من غير تسجيل ده بيبان كأن الكاميرا
      // علّقت من غير سبب.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'cameraWeb.stopRecording');
      }
    }
    _recorder = null;
    if (_chunks.isEmpty) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _stage = _Stage.failed;
      });
      return;
    }
    final blob = web.Blob(
      <JSAny>[..._chunks].toJS,
      web.BlobPropertyBag(type: _recordMime),
    );
    _chunks.clear();
    Uint8List bytes;
    try {
      final buffer = await blob.arrayBuffer().toDart;
      bytes = buffer.toDart.asUint8List();
    } catch (error, stack) {
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'cameraWeb.readBlob');
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _stage = _Stage.failed;
      });
      return;
    }
    if (bytes.lengthInBytes > VideoMedia.maxBytes) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _stage = _Stage.failed;
      });
      return;
    }
    final isMp4 = _recordMime.startsWith('video/mp4');
    if (!mounted) return;
    Navigator.of(context).pop(PickedMedia.fromBytes(
      bytes: bytes,
      name: 'فيديو_${DateTime.now().millisecondsSinceEpoch}.${isMp4 ? 'mp4' : 'webm'}',
      mime: isMp4 ? 'video/mp4' : 'video/webm',
      isVideo: true,
    ));
  }

  /// المتصفح منع الكاميرا على الصفحة دي نفسها (سياسة الصفحة أو iframe
  /// من غير allow="camera") — مش المستخدم رافض، فالنص لازم يختلف.
  static bool _looksBlocked(String text) {
    final lower = text.toLowerCase();
    return lower.contains('policy') ||
        lower.contains('permission denied by system') ||
        lower.contains('blocked');
  }

  /// نص خطأ المتصفح: `Permission denied`.
  static String _errorText(Object error) {
    try {
      if (error is JSObject) {
        return error.getProperty<JSString?>('message'.toJS)?.toDart ?? '';
      }
    } catch (_) {}
    return error.toString();
  }

  /// اسم خطأ المتصفح: `NotAllowedError` / `NotFoundError` / ...
  static String _errorName(Object error) {
    try {
      if (error is JSObject) {
        final name = error.getProperty<JSString?>('name'.toJS)?.toDart;
        if (name != null && name.isNotEmpty) return name;
      }
    } catch (_) {}
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // الدوس بره الحوار أثناء التسجيل كان بيقفله وياخد التسجيل كله معاه
    // من غير أي تأكيد. طول ما بنسجّل، الحاجز مش بيقفل الحوار.
    return PopScope(
      canPop: !_recording,
      child: _buildBody(context, colors),
    );
  }

  Widget _buildBody(BuildContext context, AppColors colors) {
    return Material(
      color: colors.mediaCanvas,
      child: Stack(
        children: <Widget>[
          Positioned.fill(child: _body(context)),
          // زرار تبديل الكاميرا فوق الشمال، والإغلاق فوق اليمين — زي واتساب.
          // الزرار بيظهر بس لما تكون فيه عدسة تانية فعلًا، لكنه **مبيختفيش**
          // بعد الضغط: الفشل بيطلع رسالة، والزرار بيفضل في مكانه.
          Positioned.fill(
            child: CameraOverlayButtons(
              showSwitch: _stage == _Stage.ready && _canSwitch,
              switching: _switching,
              switchEnabled: !_recording && !_busy,
              onSwitch: () => unawaited(_switchCamera()),
              onClose: () => Navigator.of(context).maybePop(),
            ),
          ),
          if (_notice != null)
            PositionedDirectional(
              top: context.spacing.sm + Space.u48,
              start: context.spacing.md,
              end: context.spacing.md,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: Color(0xCC000000), // design-lint: ok (ستارة سوداء شفافة فوق الكاميرا على الويب)
                    borderRadius: BorderRadius.all(Radius.circular(Radii.r12)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.spacing.md,
                      vertical: context.spacing.sm,
                    ),
                    child: Text(
                      _notice!,
                      textAlign: TextAlign.center,
                      style:
                          context.texts.bodySmall?.copyWith(color: colors.onMedia),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_stage == _Stage.ready) {
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          HtmlElementView(viewType: _viewType),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.all(context.spacing.lg),
                child: Center(child: _shutter(context)),
              ),
            ),
          ),
        ],
      );
    }
    return Center(child: _message(context));
  }

  Widget _shutter(BuildContext context) {
    final colors = context.colors;
    final video = widget.video;
    return Semantics(
      button: true,
      label: video ? (_recording ? 'إيقاف التسجيل' : 'ابدأ التسجيل') : 'التقاط صورة',
      child: GestureDetector(
        // التبديل بيعمل وقفة قصيرة على الستريم؛ الضغط على الغالق في
        // اللحظة دي بيصوّر فريم فاضي وبيطلع «مش قادر» بلا سبب واضح.
        onTap: _busy || _switching
            ? null
            : () => video
                ? (_recording ? _stopRecording() : _startRecording())
                : _capturePhoto(),
        child: Container(
          width: context.sizes.iconXxl,
          height: context.sizes.iconXxl,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _recording ? colors.dangerOnMedia : colors.onMedia,
            border: Border.all(
              color: colors.mediaScrimStrong,
              width: context.sizes.borderWidth,
            ),
          ),
          child: Icon(
            video ? (recordOrStop(_recording)) : Icons.camera_alt_rounded,
            color: colors.mediaCanvas,
            size: context.sizes.iconLg,
          ),
        ),
      ),
    );
  }

  IconData recordOrStop(bool recording) =>
      recording ? Icons.stop_rounded : Icons.fiber_manual_record_rounded;

  Widget _message(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final (String title, String body, bool retry, IconData icon) =
        switch (_stage) {
      _Stage.starting => (
          'بنجهّز الكاميرا…',
          'المتصفح ممكن يسألك السماح بالكاميرا دلوقتي.',
          false,
          Icons.videocam_outlined,
        ),
      _Stage.blocked => (
          'المتصفح مانع الكاميرا على الصفحة دي',
          'الصفحة دي مش مسموح لها تستخدم الكاميرا (سياسة المتصفح أو إنها '
              'مفتوحة جوه صفحة تانية). افتح التطبيق في تاب لوحده وجرّب تاني.',
          true,
          Icons.videocam_off_outlined,
        ),
      _Stage.denied => (
          'المتصفح مش سامح بالكاميرا',
          'دوس على أيقونة القفل (أو الكاميرا) جنب عنوان الموقع فوق، '
              'حوّل «الكاميرا» لـ«سماح»، وبعدين دوس «جرّب تاني».',
          true,
          Icons.videocam_off_outlined,
        ),
      _Stage.noDevice => (
          'مفيش كاميرا متاحة',
          'المتصفح مش لاقي كاميرا على الجهاز ده. وصّلها وجرّب تاني.',
          true,
          Icons.videocam_off_outlined,
        ),
      _Stage.unsupported => (
          'المتصفح ده مش بيدعم الكاميرا',
          widget.video
              ? 'المتصفح مش بيسجل فيديو من الكاميرا. اختار فيديو من جهازك بدل التصوير.'
              : 'المتصفح مش بيدعم الكاميرا. اختار صورة من جهازك بدل التصوير.',
          false,
          Icons.videocam_off_outlined,
        ),
      _ => (
          'مش قادر أشغّل الكاميرا',
          'حصل خطأ والمتصفح ماردّش. جرّب تاني.',
          true,
          Icons.error_outline,
        ),
    };
    return Padding(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, color: colors.onMediaDim, size: context.sizes.iconXxl),
          SizedBox(height: spacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: context.typography.dialogTitle.copyWith(color: colors.onMedia),
          ),
          SizedBox(height: spacing.sm),
          Text(
            body,
            textAlign: TextAlign.center,
            style: context.typography.body.copyWith(color: colors.onMediaDim),
          ),
          if (retry) ...<Widget>[
            SizedBox(height: spacing.lg),
            OutlinedButton(
              onPressed: () => unawaited(_start()),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.onMedia,
                minimumSize: const Size.fromHeight(Sizes.touchTargetMin),
                side: BorderSide(
                  color: colors.onMediaBorder,
                  width: context.sizes.borderWidth,
                ),
              ),
              child: const Text('جرّب تاني'),
            ),
          ],
        ],
      ),
    );
  }
}
