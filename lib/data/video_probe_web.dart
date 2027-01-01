import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'video_probe_stub.dart';

@JS('document')
external JSObject get _document;

@JS('Blob')
external JSFunction get _blob;

@JS('URL')
external JSObject get _url;

/// فحص فيديو في المتصفح: المدة من `loadedmetadata`، وأول فريم من `<canvas>`.
///
/// ليه مش بلجن الفيديو؟ `video_compress_next` أندرويد/iOS بس، فالفيديو على
/// الويب كان بيتعرض ببديل بسيط من غير مصغرة ولا مدة. المتصفح نفسه عنده
/// الفيديو: عنصر `<video>` مشترك في الصفحة (مش في الشجرة) بيقرأ المدة،
/// والسحب لـ0.1 ثانية بيدي فريم حقيقي نرسمه على canvas ونطلعه JPEG.
///
/// بيرجع null لو المتصفح رفض الملف أو الفحص خد وقت أطول من المهلة.
Future<VideoProbeResult?> probeVideoBytes(
  Uint8List bytes, {
  required String mime,
  double seekSeconds = 0.5,
  int maxWidth = 480,
}) {
  final completer = Completer<VideoProbeResult?>();
  String? objectUrl;
  JSObject? video;
  Timer? guard;

  void finish(VideoProbeResult? result) {
    guard?.cancel();
    try {
      video?.callMethod<JSAny?>('remove'.toJS);
    } catch (_) {
      // العنصر اتمسح خلاص.
    }
    final url = objectUrl;
    if (url != null) {
      try {
        _url.callMethod<JSAny?>('revokeObjectURL'.toJS, url.toJS);
      } catch (_) {
        // مفيش حاجة تتأذى لو فشل.
      }
    }
    if (!completer.isCompleted) completer.complete(result);
  }

  Duration? readDuration(JSObject element) {
    try {
      final value = element.getProperty<JSNumber?>('duration'.toJS);
      final seconds = value?.toDartDouble ?? 0;
      if (!seconds.isFinite || seconds <= 0) return null;
      return Duration(milliseconds: (seconds * 1000).round());
    } catch (_) {
      return null;
    }
  }

  Uint8List? grabFrame(JSObject element, Duration? duration) {
    try {
      final rawWidth = element.getProperty<JSNumber?>('videoWidth'.toJS)?.toDartInt ?? 0;
      final rawHeight = element.getProperty<JSNumber?>('videoHeight'.toJS)?.toDartInt ?? 0;
      if (rawWidth <= 0 || rawHeight <= 0) return null;
      final scale = rawWidth > maxWidth ? maxWidth / rawWidth : 1.0;
      final width = (rawWidth * scale).round().clamp(1, maxWidth);
      final height = (rawHeight * scale).round().clamp(1, 4096);
      final canvas = _document.callMethod<JSObject>('createElement'.toJS, 'canvas'.toJS);
      canvas.setProperty('width'.toJS, width.toJS);
      canvas.setProperty('height'.toJS, height.toJS);
      final context = canvas.callMethod<JSObject?>('getContext'.toJS, '2d'.toJS);
      if (context == null) return null;
      context.callMethodVarArgs<JSAny?>(
        'drawImage'.toJS,
        <JSAny?>[
          element,
          0.toJS,
          0.toJS,
          width.toJS,
          height.toJS,
        ],
      );
      final dataUrl =
          canvas.callMethod<JSString?>('toDataURL'.toJS, 'image/jpeg'.toJS, 0.7.toJS)?.toDart;
      if (dataUrl == null) return null;
      final comma = dataUrl.indexOf(',');
      if (comma < 0) return null;
      final decoded = base64Decode(dataUrl.substring(comma + 1));
      return decoded.isEmpty ? null : decoded;
    } catch (_) {
      return null;
    }
  }

  try {
    final parts = <JSAny>[bytes.toJS].toJS;
    final options = JSObject();
    options.setProperty('type'.toJS, mime.toJS);
    final blob = _blob.callAsConstructor<JSObject>(parts, options);
    objectUrl = _url.callMethod<JSString>('createObjectURL'.toJS, blob).toDart;

    final element = _document.callMethod<JSObject>('createElement'.toJS, 'video'.toJS);
    video = element;
    element.setProperty('muted'.toJS, true.toJS);
    element.setProperty('playsInline'.toJS, true.toJS);
    element.setProperty('preload'.toJS, 'auto'.toJS);

    Duration? duration;
    element.callMethod<JSAny?>(
      'addEventListener'.toJS,
      'loadedmetadata'.toJS,
      ((JSObject _) {
        try {
          duration = readDuration(element);
          final seconds = duration?.inMilliseconds ?? 0;
          if (seconds <= 0) {
            finish(VideoProbeResult(duration: duration));
            return;
          }
          // فريم مش صفر بالظبط: أول فريم في ملفات كتير أسود.
          final target = (seekSeconds * 1000).clamp(0, (seconds / 2).round()).toDouble();
          if (target <= 0) {
            // مفيش مساحة للسحب (فيديو أقصر من لحظة): الفريم الحالي أحسن من
            // ما نستنى حدث مش جاي.
            finish(VideoProbeResult(
              thumbnail: grabFrame(element, duration),
              duration: duration,
            ));
            return;
          }
          element.setProperty('currentTime'.toJS, (target / 1000).toJS);
        } catch (_) {
          finish(VideoProbeResult(duration: duration));
        }
      }).toJS,
    );

    element.callMethod<JSAny?>(
      'addEventListener'.toJS,
      'seeked'.toJS,
      ((JSObject _) {
        finish(VideoProbeResult(
          thumbnail: grabFrame(element, duration),
          duration: duration ?? readDuration(element),
        ));
      }).toJS,
    );

    element.callMethod<JSAny?>(
      'addEventListener'.toJS,
      'error'.toJS,
      ((JSObject _) {
        finish(null);
      }).toJS,
    );

    element.setProperty('src'.toJS, objectUrl.toJS);
    element.callMethod<JSAny?>('load'.toJS);

    // الملفات الغريبة أو المتصفح اللي ما بيبعتش حدث: منسيبش الشات مستني.
    // design-lint: ok — مهلة انتظار المتصفح، مش حركة.
    guard = Timer(const Duration(seconds: 10), () { // design-lint: ok (مؤقت أو مهلة، مش حركة)
      finish(VideoProbeResult(duration: duration));
    });
  } catch (_) {
    finish(null);
  }

  return completer.future;
}
