import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:http/http.dart' as http;

import 'media_cache.dart';
import 'media_service.dart';
import 'video_probe.dart';
import 'video_service.dart';

/// مصغرة/مدة مستخرجة من فيديو اترفع قبل ما المولّد يتنزل.
///
/// الرسايل القديمة اتحفظت في الداتابيز بلا `thumb` ولا `duration_ms` (وقتها
/// المولّد كان بلجن أندرويد/iOS بس، فالويب كان بيوقّع مسار من غير مصغرة).
/// الفقاعة بتستخدم الخدمة دي عشان تطلّع الفريم والمدة من الفيديو نفسه وقت
/// العرض، بدل ما تفضل مربع مسطّح للأبد.
class VideoBackfill {
  const VideoBackfill({this.thumbnail, this.duration});

  final Uint8List? thumbnail;
  final Duration? duration;

  bool get isEmpty => thumbnail == null && duration == null;
}

/// كاش في الذاكرة + منع تكرار الشغل لنفس المسار.
class VideoBackfillService {
  VideoBackfillService._();

  static final VideoBackfillService instance = VideoBackfillService._();

  /// سقف التنزيل على الويب: نزّل فيديو ٤٠ ميجا عشان فريم واحد مرفوض.
  static const int maxDownloadBytes = 20 * 1024 * 1024;

  /// خطّاف للاختبارات: بدل الشبكة والبلجن، بنسأل الدالة دي.
  /// الإنتاج مبيلمسهوش أبدًا (بيفضل null).
  @visibleForTesting
  Future<VideoBackfill?> Function(String path, int sizeBytes)? debugLoader;

  /// تصفير الحالة بين الاختبارات (الخدمة singleton).
  @visibleForTesting
  void debugReset() {
    _done.clear();
    _inflight.clear();
    _queue = Future<void>.value();
  }

  /// سقف الكاش: كل مدخل بيحمل بايتات مصغّرة، والسكرول في شات طويل كان
  /// بيخليها تكبر للأبد في الرام (جهاز 2 جيجا بيقفل). أول ما نعدّي السقف
  /// بنطرد أقدم مسار، واللي بيتطرد بيتحسب تاني لو رجع للشاشة.
  static const int maxCached = 120;

  final Map<String, VideoBackfill> _done = <String, VideoBackfill>{};
  final Map<String, Future<VideoBackfill?>> _inflight =
      <String, Future<VideoBackfill?>>{};

  /// طابور: فحص واحد في المرة. الشات ممكن يبني كذا فقاعة في نفس اللحظة
  /// (سكرول سريع)، ومن غير الطابور ده كان ممكن ينزّل كذا فيديو مع بعض.
  Future<void> _queue = Future<void>.value();

  /// نتيجة جاهزة من الكاش، أو null.
  VideoBackfill? cached(String path) => _done[path];

  /// بتستخرج المصغرة/المدة مرة واحدة لكل مسار.
  Future<VideoBackfill?> forPath(String path, {int sizeBytes = 0}) {
    final done = _done[path];
    if (done != null) return Future<VideoBackfill?>.value(done);
    final running = _inflight[path];
    if (running != null) return running;

    Future<VideoBackfill?> run() async {
      try {
        final result = await _load(path, sizeBytes);
        if (result != null && !result.isEmpty) {
          _done[path] = result;
          while (_done.length > maxCached) {
            _done.remove(_done.keys.first);
          }
        }
        return result;
      } catch (_) {
        return null;
      }
    }

    final future = _queue.then((_) => run());
    _queue = future.then<void>((_) {}, onError: (_) {});
    _inflight[path] = future;
    unawaited(future.whenComplete(() => _inflight.remove(path)));
    return future;
  }

  Future<VideoBackfill?> _load(String path, int sizeBytes) async {
    final hook = debugLoader;
    if (hook != null) return hook(path, sizeBytes);
    if (kIsWeb) {
      if (sizeBytes > maxDownloadBytes) return null;
      final url = await MediaService.instance.signedUrl(path);
      if (url == null || url.isEmpty) return null;
      // مهلة: طلب عالق على الويب كان بيوقف الطابور كله (كل فيديو بعده
      // مستني)، فالمصغّرات ما بتظهرش أبدًا في الجلسة دي.
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 20)); // design-lint: ok (مهلة شبكة، مش حركة)
      if (response.statusCode != 200) return null;
      final probe = await probeVideoBytes(response.bodyBytes, mime: 'video/mp4');
      return VideoBackfill(
        thumbnail: probe?.thumbnail,
        duration: probe?.duration,
      );
    }
    // الموبايل: نفس الملف اللي المشغل بيستخدمه، والبلجن المحلي بيطلع الفريم.
    final file = await MediaCache.instance.getStreamed(path);
    if (file == null) return null;
    final thumb = await VideoService.instance.thumbnailFor(file);
    final duration = await VideoService.instance.durationOf(file);
    Uint8List? bytes;
    if (thumb != null) {
      try {
        bytes = await thumb.readAsBytes();
      } catch (_) {
        bytes = null;
      }
      await VideoService.instance.discard(thumb);
    }
    return VideoBackfill(thumbnail: bytes, duration: duration);
  }
}
