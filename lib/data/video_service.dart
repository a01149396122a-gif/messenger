import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

/// توليد الصورة المصغرة للفيديو.
///
/// الصورة المصغرة بتتولد على الجهاز قبل الرفع: الفقاعة بتعرضها فورًا،
/// والمستقبل بيعرف شكل الفيديو من غير ما ينزّله. لو التوليد فشل (جهاز قديم
/// أو ملف غريب) مش بنمنع الإرسال — الفقاعة بتعرض بديل بسيط والفيديو
/// بيتشغل عادي.
class VideoService {
  VideoService._();

  static final VideoService instance = VideoService._();

  /// عرض المصغرة بالبكسل. الفقاعة ٢٢٠ نقطة، وده كفاية لشاشة ٣x.
  static const int thumbnailWidth = 480;

  /// جودة JPEG — المصغرة بتتبعت كملف تاني، فحجمها مهم.
  static const int thumbnailQuality = 70;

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

  /// مسح مصغرة مؤقتة بعد ما تترفع فعلاً.
  Future<void> discard(File? thumb) async {
    if (thumb == null) return;
    try {
      if (await thumb.exists()) await thumb.delete();
    } catch (_) {
      // اتمسحت خلاص
    }
  }
}
