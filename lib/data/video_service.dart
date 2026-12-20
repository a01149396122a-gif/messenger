import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:video_compress/video_compress.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

/// نتيجة ضغط فيديو.
class CompressedVideo {
  const CompressedVideo({
    required this.file,
    required this.size,
    required this.originalSize,
    required this.fits,
    this.duration,
  });

  final File file;
  final int size;
  final int originalSize;

  /// دخل تحت الحد بعد الضغط؟
  final bool fits;

  /// طول الفيديو الأصلي (لو معروف) — بنحسب منه المدة اللي تنفع.
  final Duration? duration;
}

/// تجهيز الفيديو على الجهاز: الضغط والصورة المصغرة.
///
/// **الضغط:** فيديو موبايل دقيقة واحدة بيبقى ٨٠–١٥٠ ميجا، فرفضه لأنه أكبر
/// من الحد معناه رفض أغلب فيديوهات المستخدم. بنضغطه على الجهاز أول (720p،
/// وبعدين 480p لو لسه أكبر) باستخدام أدوات النظام عبر video_compress —
/// مفيش ffmpeg ولا حجم زيادة في الـAPK.
///
/// **المصغرة:** بتتولد من الفيديو **الأصلي** مش المضغوط، عشان تبقى أوضح.
class VideoService {
  VideoService._();

  static final VideoService instance = VideoService._();

  /// عرض المصغرة بالبكسل. الفقاعة ٢٢٠ نقطة، وده كفاية لشاشة ٣x.
  static const int thumbnailWidth = 480;

  /// جودة JPEG — المصغرة بتتبعت كملف تاني، فحجمها مهم.
  static const int thumbnailQuality = 70;

  /// جودة المرحلة الأولى والثانية.
  ///
  /// 720p الأول: مقاس معقول للمشاهدة على الموبايل وحجمه عادة ربع الأصل.
  /// لو لسه أكبر من الحد، بنعيد من الأصل بـ480p — مش من ناتج 720p، عشان
  /// ما نضاعفش فقدان الجودة.
  static const VideoQuality firstQuality = VideoQuality.Res1280x720Quality;
  static const VideoQuality fallbackQuality = VideoQuality.Res640x480Quality;

  Directory? _dir;

  Future<Directory> _thumbDir() async {
    final existing = _dir;
    if (existing != null && await existing.exists()) return existing;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/video_thumbs');
    if (!await dir.exists()) await dir.create(recursive: true);
    _dir = dir;
    return dir;
  }

  /// مصغرة من الفيديو، أو null لو مش قادر.
  Future<File?> thumbnailFor(File video) async {
    try {
      final dir = await _thumbDir();
      final path = await VideoThumbnail.thumbnailFile(
        video: video.path,
        thumbnailPath: dir.path,
        imageFormat: ImageFormat.JPEG,
        maxWidth: thumbnailWidth,
        quality: thumbnailQuality,
        timeMs: 0,
      );
      if (path == null || path.isEmpty) return null;
      final file = File(path);
      if (!await file.exists()) return null;
      if (await file.length() == 0) {
        await file.delete();
        return null;
      }
      return file;
    } catch (_) {
      // مش حرج: الفيديو بيتبعت من غير مصغرة.
      return null;
    }
  }

  /// بيرجع طول الفيديو، أو null لو مش قادر.
  Future<Duration?> durationOf(File video) async {
    try {
      final info = await VideoCompress.getMediaInfo(video.path);
      final ms = info.duration;
      if (ms == null || ms <= 0) return null;
      return Duration(milliseconds: ms.round());
    } catch (_) {
      return null;
    }
  }

  /// بيضغط فيديو لحد ما يدخل تحت [maxBytes]، وبيبلّغ التقدم (٠..١).
  ///
  /// بيرجع null لو الضغط نفسه فشل (بلاجن مش متاح / ملف غريب) — ساعتها
  /// اللي بينادي بيقول للمستخدم برسالة واضحة. لو الضغط نجح ولسه أكبر من
  /// الحد، بيرجع الناتج بـ`fits = false` عشان تتحسب المدة اللي تنفع.
  Future<CompressedVideo?> compressToFit({
    required File video,
    required int maxBytes,
    required void Function(double progress) onProgress,
  }) async {
    final originalSize = await video.length();
    final duration = await durationOf(video);

    final first = await _compress(
      video.path,
      firstQuality,
      (p) => onProgress(p * 0.6),
    );
    if (first == null) return null;

    var best = first;
    var bestSize = await first.length();
    if (bestSize > maxBytes) {
      final second = await _compress(
        video.path,
        fallbackQuality,
        (p) => onProgress(0.6 + p * 0.35),
      );
      if (second != null) {
        final secondSize = await second.length();
        if (secondSize > 0 && secondSize < bestSize) {
          best = second;
          bestSize = secondSize;
        }
      }
    }
    onProgress(1);

    return CompressedVideo(
      file: best,
      size: bestSize,
      originalSize: originalSize,
      fits: bestSize <= maxBytes,
      duration: duration,
    );
  }

  /// ضغطة واحدة بجودة معيّنة. بترجع الملف لو نجح، أو null.
  Future<File?> _compress(
    String path,
    VideoQuality quality,
    void Function(double progress) onProgress,
  ) async {
    Subscription? subscription;
    try {
      subscription = VideoCompress.compressProgress$.subscribe((value) {
        if (value.isFinite) onProgress(value.clamp(0.0, 1.0));
      });
      final info = await VideoCompress.compressVideo(
        path,
        quality: quality,
        deleteOrigin: false,
        includeAudio: true,
        frameRate: 30,
      );
      final file = info?.file;
      if (file == null) return null;
      if (!await file.exists() || await file.length() == 0) return null;
      return file;
    } catch (_) {
      return null;
    } finally {
      subscription?.unsubscribe();
    }
  }

  /// مسح ملف مؤقت (مصغرة أو ناتج ضغط) بعد ما خلص دوره.
  Future<void> discard(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // اتمسح خلاص
    }
  }
}
