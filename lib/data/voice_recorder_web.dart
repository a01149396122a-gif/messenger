import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'voice_playback_support.dart';

/// خطأ من المتصفح بنص مفهوم لـ[VoiceService] (بيصنّفه لنوع السبب).
class VoiceRecorderError implements Exception {
  VoiceRecorderError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// تسجيل الصوت على الويب بـ`MediaRecorder` مباشرة.
///
/// ليه مش بلجن `record`؟ على الويب البلجن بيكتب في مجلد مؤقت
/// (`getTemporaryDirectory`) وده مالوش وجود في المتصفح، وبيرجّع `webm` في
/// كروم — وصيغة مش مسموحة في الباكيت (السماح: mp4/aac/ogg/mpeg). هنا بنسجل
/// بالصيغة اللي المتصفح بيدعمها **ومسموحة عندنا**، وبنرجّع البايتس نفسها
/// بدل مسار ملف، فالتسجيل بيشتغل من غير أي ملف على القرص.
class VoiceRecorderWeb {
  /// الصيغ المسموحة في الباكيت، بالأفضلية.
  ///
  /// - `audio/mp4`: كروم الحديث وسفاري (AAC جوه mp4) — بيتقرأ على أندرويد
  ///   وعلى كل المتصفحات.
  /// - `audio/ogg`: فايرفوكس (Opus).
  ///
  /// `audio/webm` مش في القائمة عن قصد: كروم القديم بيسجل بيه بس، والباكيت
  /// بيرفضه (415)، فبدل ما التسجيل يخلص ويرجع برسالة «النوع مش مسموح»
  /// بنقول للمستخدم من الأول إن المتصفح مش مدعوم.
  static const List<String> candidateMimes = <String>[
    'audio/mp4',
    'audio/ogg;codecs=opus',
  ];

  web.MediaStream? _stream;
  web.MediaRecorder? _recorder;
  final List<web.Blob> _chunks = <web.Blob>[];
  String _mime = '';
  bool _recording = false;

  bool get isRecording => _recording;

  String get mime => _mime.isEmpty ? candidateMimes.first : _mime;

  /// امتداد الملف اللي بيتحفظ بيه الاسم — الباكيت بيحدد النوع من mime اللي
  /// بنبعته، والامتداد للعرض بس.
  String get extension => audioExtensionForMime(mime);

  /// الصيغة اللي المتصفح ده بيسجل بيها من القائمة، أو null لو مفيش.
  static String? supportedMime() {
    for (final mime in candidateMimes) {
      // **مايتسجلش نوع المشغّل مايعرفوش.** التسجيل بنوع مش مدعوم كان
      // بيرفع رسالة صوت بتطلع في الشات ومابتعملش حاجة لما تتلمس، والقايمة
      // المشتركة (`data/voice_playback_support.dart`) هي المرجع.
      if (!isVoicePlaybackMime(mime)) continue;
      try {
        if (web.MediaRecorder.isTypeSupported(mime)) return mime;
      } catch (_) {
        // متصفح قديم من غير MediaRecorder خالص
      }
    }
    return null;
  }

  static bool get supported => supportedMime() != null;

  /// بيطلب الميك ويبدأ التسجيل. بيرمي [VoiceRecorderError] بنص فيه اسم خطأ
  /// المتصفح (NotAllowedError / NotFoundError / NotReadableError) عشان
  /// [VoiceService] يصنّفه ويقول للمستخدم السبب الحقيقي.
  Future<void> start() async {
    final mime = supportedMime();
    if (mime == null) {
      throw VoiceRecorderError(
        'UnsupportedError: المتصفح ده مش بيسجل صيغة صوت مدعومة',
      );
    }
    web.MediaStream stream;
    try {
      stream = await web.window.navigator.mediaDevices
          .getUserMedia(web.MediaStreamConstraints(audio: true.toJS))
          .toDart;
    } catch (error) {
      throw VoiceRecorderError(_describe(error));
    }
    final recorder = web.MediaRecorder(
      stream,
      web.MediaRecorderOptions(mimeType: mime, audioBitsPerSecond: 64000),
    );
    _chunks.clear();
    recorder.ondataavailable = ((web.BlobEvent event) {
      if (event.data.size > 0) _chunks.add(event.data);
    }).toJS;
    try {
      recorder.start();
    } catch (error) {
      _stopTracks(stream);
      throw VoiceRecorderError(_describe(error));
    }
    _stream = stream;
    _recorder = recorder;
    _mime = mime;
    _recording = true;
  }

  /// بيوقف التسجيل ويرجّع البايتس (أو null لو مفيش تسجيل).
  Future<Uint8List?> stop() async {
    final recorder = _recorder;
    if (recorder == null) return null;
    _recording = false;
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
      // onstop ممكن ما يوصلش لو التاب اتقفل/التراك وقف فجأة.
      await stopped.future
          .timeout(const Duration(seconds: 10)); // design-lint: ok (مؤقت أو مهلة، مش حركة)
    } catch (_) {}
    final stream = _stream;
    _stream = null;
    _recorder = null;
    _stopTracks(stream);
    if (_chunks.isEmpty) return null;
    final blob =
        web.Blob(<JSAny>[..._chunks].toJS, web.BlobPropertyBag(type: mime));
    _chunks.clear();
    try {
      final buffer = await blob.arrayBuffer().toDart;
      return buffer.toDart.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// إلغاء: بيوقف التسجيل ويرمي اللي اتسجل.
  Future<void> cancel() async {
    final recorder = _recorder;
    _recording = false;
    _recorder = null;
    final stream = _stream;
    _stream = null;
    _chunks.clear();
    try {
      recorder?.stop();
    } catch (_) {}
    _stopTracks(stream);
  }

  void _stopTracks(web.MediaStream? stream) {
    if (stream == null) return;
    try {
      final tracks = stream.getTracks().toDart;
      for (final track in tracks) {
        track.stop();
      }
    } catch (_) {}
  }

  /// اسم خطأ المتصفح + نصه: `NotAllowedError: Permission denied`.
  ///
  /// من غير كده `toString` على رفض promise بيرجّع «[object DOMException]»
  /// والتصنيف ما بيعرفش يفرّق بين «مرفوض» و«مشغول» و«مفيش ميك».
  static String _describe(Object error) {
    try {
      if (error is JSObject) {
        final name = error.getProperty<JSString?>('name'.toJS)?.toDart;
        final message = error.getProperty<JSString?>('message'.toJS)?.toDart;
        if (name != null && name.isNotEmpty) {
          return '$name: ${message ?? ''}';
        }
      }
    } catch (_) {}
    return error.toString();
  }
}
