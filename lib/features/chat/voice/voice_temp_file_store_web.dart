import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'audio_recorder_adapter.dart';

/// تسجيل صوتي في الذاكرة: البايتس ونوعها زي ما المتصفح رجّعهم.
typedef VoiceBlob = ({Uint8List bytes, String mime});

/// تنفيذ [VoiceTempFileStore] للمتصفح.
///
/// `record` على الويب مابيكتبش ملف على القرص: بعد `stop()` بيرجّع لينك
/// `blob:` للبايتس اللي في الذاكرة. فالـ«مسار» هنا هو اللينك ده، والحجم
/// والبايتس بيتقروا منه مرة واحدة وبيتحفظوا في الذاكرة، عشان قراءة الحجم
/// وقراءة البايتس ما يبقوش طلبين لنفس التسجيل.
class WebVoiceTempFileStore implements VoiceTempFileStore {
  final Map<String, VoiceBlob> _blobs = <String, VoiceBlob>{};

  @override
  Future<int> sizeOf(String path) async {
    final VoiceBlob blob = await _read(path);
    return blob.bytes.lengthInBytes;
  }

  @override
  Future<void> delete(String path) async {
    _blobs.remove(path);
    _revoke(path);
  }

  /// بايتس التسجيل ونوعه، أو null لو مفيش حاجة على المسار ده.
  Future<VoiceBlob?> bytesOf(String path) => _read(path);

  /// بيقرا التسجيل مرة واحدة وبعدها بيرجّعه من الذاكرة.
  ///
  /// الفشل بيرمي بدل ما يرجّع صفر بايت: الحجم صفر معناه في الماكينة «مفيش
  /// تسجيل»، والماكينة ساعتها بتقفل من غير أي رسالة — يعني المستخدم بيسجل
  /// وصوته يختفي في سكوت. الخطأ بيوصله كرسالة من `onRecorderError`.
  Future<VoiceBlob> _read(String path) async {
    final VoiceBlob? cached = _blobs[path];
    if (cached != null) return cached;
    final VoiceBlob? blob = await _fetch(path);
    if (blob == null) {
      throw StateError('voice recording is not readable');
    }
    _blobs[path] = blob;
    return blob;
  }

  /// بيقرا بايتس لينك `blob:` بـXHR.
  ///
  /// مفيش `dart:io` في المتصفح، و`package:http` بيبعت الطلب من غير ما نعرف
  /// نوع الملف، فبنقرا اللينك بـ`arraybuffer` وبناخد النوع من الهيدر.
  Future<VoiceBlob?> _fetch(String path) {
    // لينك blob محلي، وأي حاجة تانية مش تسجيل: مفيش طلب يتعمل.
    if (!path.startsWith('blob:')) return Future<VoiceBlob?>.value(null);
    final xhr = web.XMLHttpRequest();
    final done = Completer<VoiceBlob?>();
    Timer? watchdog;

    void finish(VoiceBlob? value) {
      watchdog?.cancel();
      if (done.isCompleted) return;
      done.complete(value);
    }

    xhr.open('GET', path);
    xhr.responseType = 'arraybuffer';
    xhr.addEventListener(
      'load',
      ((web.Event _) {
        final JSArrayBuffer? buffer = xhr.response as JSArrayBuffer?;
        if (buffer == null) {
          finish(null);
          return;
        }
        final Uint8List bytes = Uint8List.view(buffer.toDart);
        if (bytes.isEmpty) {
          finish(null);
          return;
        }
        finish((
          bytes: bytes,
          mime: xhr.getResponseHeader('Content-Type') ?? '',
        ));
      }).toJS,
    );
    xhr.addEventListener('error', ((web.Event _) => finish(null)).toJS);
    xhr.addEventListener('abort', ((web.Event _) => finish(null)).toJS);
    // لينك محلي المفروض يرد في أجزاء من الثانية: لو علّق يبقى اتقفل.
    watchdog = Timer(
      const Duration(seconds: 10), // design-lint: ok (مهلة، مش حركة)
      () {
        if (done.isCompleted) return;
        xhr.abort();
        finish(null);
      },
    );
    xhr.send();
    return done.future;
  }

  /// بيسيب اللينك المؤقت من المتصفح — الذاكرة اللي وراه بتفضل لحد ما
  /// الصفحة تتقفل لو ما اتعملش.
  void _revoke(String path) {
    if (!path.startsWith('blob:')) return;
    try {
      web.URL.revokeObjectURL(path);
    } catch (_) {
      // متصفح قديم من غير revokeObjectURL: البايتس بتتمسح مع الصفحة.
    }
  }
}
