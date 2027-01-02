import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;

import 'package:web/web.dart' as web;

import '../../../data/voice_playback_support.dart';
import 'audio_recorder_adapter.dart';

/// مسجل الويب: `MediaRecorder` مباشرة، من غير مكتبة `record`.
///
/// ليه مش `record`؟ اختيارها للنوع بيصدّق `MediaRecorder.isTypeSupported`،
/// والمتصفح بيسيب عليها: بيرجّع true لـ`audio/mp4;codecs=mp4a.40.2` وبعدين
/// الباني بيرمي `NotSupportedError` لنفس النص. النتيجة إن التسجيل بيفشل
/// والمستخدم بيشوف «التسجيل مش متاح في المتصفح ده» وهو متصفح سليم.
///
/// القاعدة هنا: النوع بيتصدّق لما الباني يقبله فعلًا. بنجرّب الأنواع
/// بالترتيب، وأول واحد يتبني هو اللي بيسجل — والبسيط `audio/mp4` أول واحد
/// لأنه اللي بيقبله المتصفح اللي بيكدب في السؤال.
///
/// المخرَج نفس شكل `record`: لينك `blob:` للبايتس اللي في الذاكرة، فمخزن
/// التسجيل ([WebVoiceTempFileStore]) ما بيفرقش مين سجل.
class WebAudioRecorderAdapter implements AudioRecorderAdapter {
  /// الأنواع اللي بنجرّبها بالترتيب.
  ///
  /// البسيط الأول: المتصفح اللي بيقول «أيوه» لنسخة بباراميتر كوديك وبعدين
  /// بيرفضها في الباني بيقبل `audio/mp4` عادي ويسجل بيه AAC. اللي بعده
  /// نسخ بباراميتر لمتصفح بيفضّلها، وبعدها ogg (فايرفوكس) — والباكيت
  /// بيقبل `audio/ogg` كمان.
  static const List<String> candidates = <String>[
    'audio/mp4',
    'audio/mp4;codecs=mp4a',
    'audio/mp4;codecs=mp4a.40.2',
    'audio/aac',
    'audio/ogg;codecs=opus',
    'audio/ogg',
  ];

  web.MediaStream? _stream;
  web.MediaRecorder? _recorder;
  final List<web.Blob> _chunks = <web.Blob>[];
  final StreamController<AudioCaptureState> _stateController =
      StreamController<AudioCaptureState>.broadcast(sync: true);
  final StreamController<AudioCaptureStop> _stopController =
      StreamController<AudioCaptureStop>.broadcast(sync: true);
  String _mime = '';
  bool _granted = false;

  web.AudioContext? _context;
  web.AnalyserNode? _analyser;

  /// النوع اللي التسجيل بيمشي بيه فعلًا (بعد ما الباني قبله).
  String get mime => _mime;

  @override
  Stream<AudioCaptureState> get stateChanges => _stateController.stream;

  @override
  Stream<AudioCaptureStop> get stoppedEvents => _stopController.stream;

  @override
  Future<bool> hasPermission() async => _granted && _stream != null;

  @override
  Future<bool> requestPermission() async {
    if (_granted && _stream != null) return true;
    try {
      await _openStream();
      _granted = true;
      return true;
    } catch (error) {
      // رفض الإذن مش عطل: الماكينة بتقول للمستخدم إنها محتاجة الميك.
      if (_denied(error)) return false;
      rethrow;
    }
  }

  Future<web.MediaStream> _openStream() async {
    final existing = _stream;
    if (existing != null) return existing;
    final stream = await web.window.navigator.mediaDevices
        .getUserMedia(web.MediaStreamConstraints(audio: true.toJS))
        .toDart;
    _stream = stream;
    return stream;
  }

  @override
  Future<void> start({
    required String filePath,
    required int sampleRateHz,
    required int bitRateBps,
  }) async {
    final stream = await _openStream();
    // البناء هو الفحص: أي نوع الباني بيرفضه بيتخطى، وآخر واحد يتبني هو
    // اللي بيسجل.
    final recorder = _buildRecorder(stream, bitRateBps);
    _chunks.clear();
    recorder.ondataavailable = ((web.BlobEvent event) {
      if (event.data.size > 0) _chunks.add(event.data);
    }).toJS;
    _recorder = recorder;
    _mime = recorder.mimeType;
    _wireAnalyser(stream);
    recorder.onstop = ((web.Event _) {
      if (!identical(_recorder, recorder)) return;
      _recorder = null;
      _teardownAudio();
      _stateController.add(AudioCaptureState.stopped);
      _stopController.add(const AudioCaptureStop(reason: 'platform'));
    }).toJS;
    recorder.start(200);
    _stateController.add(AudioCaptureState.recording);
  }

  web.MediaRecorder _buildRecorder(web.MediaStream stream, int bitRateBps) {
    Object? lastError;
    for (final mime in candidates) {
      // نفس حارس المسجّل التاني: مايتسجلش نوع المشغّل مايعرفوش، وإلا
      // الرسالة بتوصل وتطلع في الشات من غير ما تشتغل.
      if (!isVoicePlaybackMime(mime)) continue;
      try {
        return web.MediaRecorder(
          stream,
          web.MediaRecorderOptions(
            mimeType: mime,
            audioBitsPerSecond: bitRateBps,
          ),
        );
      } catch (error) {
        // النوع ده مش مقبول في الباني، مهما كان `isTypeSupported` قال.
        lastError = error;
      }
    }
    throw StateError(
      'MediaRecorder: no supported audio type in this browser ($lastError)',
    );
  }

  @override
  Future<void> pause() async {
    final recorder = _recorder;
    if (recorder == null || recorder.state != 'recording') return;
    recorder.pause();
    _stateController.add(AudioCaptureState.paused);
  }

  @override
  Future<void> resume() async {
    final recorder = _recorder;
    if (recorder == null || recorder.state != 'paused') return;
    recorder.resume();
    _stateController.add(AudioCaptureState.recording);
  }

  /// بيوقف التسجيل ويرجّع لينك `blob:` للبايتس، أو null لو مفيش تسجيل.
  @override
  Future<String?> stop() async {
    final recorder = _recorder;
    if (recorder == null) return null;
    final stopped = Completer<void>();
    recorder.onstop = ((web.Event _) {
      if (!stopped.isCompleted) stopped.complete();
      _stateController.add(AudioCaptureState.stopped);
      _stopController.add(const AudioCaptureStop(reason: 'stop'));
    }).toJS;
    try {
      recorder.stop();
    } catch (_) {
      if (!stopped.isCompleted) stopped.complete();
    }
    try {
      // onstop ممكن ما يوصلش لو التاب اتقفل أو التراك وقف فجأة.
      await stopped.future
          .timeout(const Duration(seconds: 10)); // design-lint: ok (مؤقت أو مهلة، مش حركة)
    } catch (e) {
      // مش خطأ مستخدم: ده وقف تسجيل اتأخر. بيتسجل عشان لو التسجيلات
      // بدأت تعلّق نعرف من اللوج بدل ما يفضل صامت.
      debugPrint('voice_web_recorder: stop timeout: $e');
    }
    _recorder = null;
    // النوع اللي سجل بيه فعلًا: هو المرجع لاسم الملف ونوع الرفع.
    if (recorder.mimeType.isNotEmpty) _mime = recorder.mimeType;
    final chunks = <web.Blob>[..._chunks];
    _chunks.clear();
    _teardownAudio();
    _stateController.add(AudioCaptureState.stopped);
    if (chunks.isEmpty) return null;
    final blob = web.Blob(
      <JSAny>[...chunks].toJS,
      web.BlobPropertyBag(type: _mime),
    );
    return web.URL.createObjectURL(blob);
  }

  @override
  Future<void> cancel() async {
    final recorder = _recorder;
    _recorder = null;
    _chunks.clear();
    if (recorder != null) {
      try {
        recorder.stop();
      } catch (_) {
        // مش مسجل أصلًا
      }
      _stateController.add(AudioCaptureState.stopped);
      _stopController.add(const AudioCaptureStop(reason: 'cancel'));
    }
    _teardownAudio();
  }

  @override
  Future<double> readDbFs() async {
    final analyser = _analyser;
    if (analyser == null) return -160;
    try {
      final data = Float32List(analyser.fftSize.toInt());
      analyser.getFloatTimeDomainData(data.toJS);
      double peak = 0;
      for (final value in data) {
        final magnitude = value.abs();
        if (magnitude > peak) peak = magnitude;
      }
      if (peak <= 0) return -160;
      // نفس حساب المكتبة: 20 × لوغاريتم الذروة.
      return (20 * (math.log(peak) / math.ln10)).clamp(-160.0, 0.0);
    } catch (_) {
      return -160;
    }
  }

  Future<void> dispose() async {
    await cancel();
    _stream = null;
    _granted = false;
  }

  /// محلل الموجة: مفيش صوت بيتسجل من غيره بشكل حقيقي.
  ///
  /// فشله مش بيوقف التسجيل: الموجة تطلع مستقيمة والتسجيل شغال.
  void _wireAnalyser(web.MediaStream stream) {
    try {
      final context = web.AudioContext();
      _context = context;
      // المتصفح ممكن يبدأ السياق موقوف (سياسة التشغيل التلقائي): بنحاول
      // نكمّله من غير ما نستنى، والتسجيل نفسه مش متوقف عليه.
      context.resume().toDart.ignore();
      final source = context.createMediaStreamSource(stream);
      final analyser = context.createAnalyser();
      analyser.fftSize = 1024;
      analyser.smoothingTimeConstant = 0.3;
      source.connect(analyser);
      _analyser = analyser;
    } catch (_) {
      _analyser = null;
    }
  }

  void _teardownAudio() {
    _analyser = null;
    final context = _context;
    _context = null;
    if (context != null) {
      try {
        context.close().toDart.ignore();
      } catch (_) {
        // مقفول خلاص
      }
    }
    final stream = _stream;
    _stream = null;
    if (stream == null) return;
    try {
      for (final track in stream.getTracks().toDart) {
        track.stop();
      }
    } catch (_) {
      // التركات بتتقفل مع الصفحة
    }
  }

  /// رفض إذن الميك بييجي كـDOMException اسمه NotAllowedError.
  bool _denied(Object error) {
    final text = _describe(error).toLowerCase();
    return text.contains('notallowed') ||
        text.contains('permissiondenied') ||
        text.contains('securityerror');
  }

  /// اسم خطأ المتصفح + نصه بدل «[object DOMException]».
  static String _describe(Object error) {
    try {
      if (error is JSObject) {
        final name = error.getProperty<JSString?>('name'.toJS)?.toDart;
        final message = error.getProperty<JSString?>('message'.toJS)?.toDart;
        if (name != null && name.isNotEmpty) return '$name: ${message ?? ''}';
      }
    } catch (_) {
      // مش كائن JS
    }
    return error.toString();
  }
}
