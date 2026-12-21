import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:video_compress_next/video_compress_next.dart';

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
/// من الحد معناه رفض أغلب فيديوهات المستخدم. بنضغطه على الجهاز بإنكودر
/// الجهاز نفسه (Media3 على أندرويد وAVFoundation على iOS) — مفيش ffmpeg
/// ولا حجم زيادة في الـAPK.
///
/// الضغط مش تخمين جودة: بنحسب البِت ريت من مدة الفيديو والحجم المستهدف،
/// فالفيديو بيدخل تحت الحد من أول مرة في الغالب. ولو الإنكودر عدّى شوية،
/// فيه مرحلة تانية بـ٦٠٪ من البِت ريت و480p.
///
/// **المصغرة:** بتتولد من الفيديو **الأصلي** مش المضغوط، عشان تبقى أوضح.
class VideoService {
  VideoService._();

  static final VideoService instance = VideoService._();

  /// عرض المصغرة بالبكسل. الفقاعة ٢٢٠ نقطة، وده كفاية لشاشة ٣x.
  static const int thumbnailWidth = 480;

  /// جودة JPEG — المصغرة بتتبعت كملف تاني، فحجمها مهم.
  static const int thumbnailQuality = 70;

  /// أول مرحلة: 720p. لو الإنكودر عدّى الحد، التانية 480p.
  static const int firstShortSide = 720;
  static const int fallbackShortSide = 480;

  /// أقل من كده الصورة بتتفكك مهما كان المقاس.
  static const int minVideoBitrate = 200000;

  /// بِت ريت الضغط الافتراضي (720p، 30 إطار). 2 ميجابت/ثانية ≈ 15 ميجا
  /// في الدقيقة — واضح جدًا على شاشة موبايل، وتلت حجم فيديو الموبايل العادي.
  static const int defaultVideoBitrate = 2000000;

  /// أقل من كده الضغط مش مستاهل: إعادة ترميز ملف صغير بتاخد وقت وبطارية
  /// من غير توفير محسوس.
  static const int compressFloor = 3 * 1024 * 1024;

  /// الصوت بيتعاد ترميزه AAC بنفس المعدل في المرحلتين.
  static const int audioBitrate = 96000;

  /// سقف البِت ريت للفيديو المضغوط: 720p مش محتاج أكتر من كده.
  ///
  /// [bitrateFor] بيحسب البِت ريت اللي يخلّي الملف يدخل تحت الحد، وده صح
  /// للفيديوهات الطويلة. لكن لما الحد بقى ١٥٠ ميجا، دقيقة واحدة كانت
  /// بتطلع ~١٩ ميجابت/ث — يعني الفيديو مايتضغطش خالص (قياس فعلي: ٦ ثواني
  /// على ١٩ ميجا = ١٠.٢ ميجا، وعلى ٦ ميجا = ٤.٥ ميجا). السقف ده بيرجّع
  /// السلوك اللي كان وقت ما الحد كان ٥٠ ميجا، والفيديوهات الطويلة لسه
  /// بتنزل تحت الحد لأن حسابها أصلاً أقل من السقف.
  static const int maxVideoBitrate = 6000000;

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
      final file = await VideoCompressor.getThumbnailFile(
        video.path,
        quality: thumbnailQuality,
        maxSide: thumbnailWidth,
        outputPath:
            '${dir.path}/thumb_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      if (!await file.exists() || await file.length() == 0) return null;
      return file;
    } catch (_) {
      // مش حرج: الفيديو بيتبعت من غير مصغرة.
      return null;
    }
  }

  /// بيرجع طول الفيديو، أو null لو مش قادر.
  Future<Duration?> durationOf(File video) async {
    try {
      final info = await VideoCompressor.getMediaInfo(video.path);
      if (info.duration.inMilliseconds <= 0) return null;
      return info.duration;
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

    VideoInfo info;
    try {
      info = await VideoCompressor.getMediaInfo(video.path);
    } catch (_) {
      return null;
    }

    final bitrate = bitrateFor(
      duration: info.duration,
      maxBytes: maxBytes,
      hasAudio: info.hasAudio,
    );
    if (bitrate == null) return null;

    var best = await _compress(
      video.path,
      videoBitrate: bitrate,
      maxShortSide: shortSideFor(bitrate),
      onProgress: (p) => onProgress(p * 0.6),
    );
    if (best == null) return null;

    var size = await best.length();
    if (size > maxBytes) {
      // الإنكودر عدّى الهدف: مرحلة تانية أهدى وبدقة أقل.
      final second = await _compress(
        video.path,
        videoBitrate: (bitrate * 0.6).round(),
        maxShortSide: fallbackShortSide,
        onProgress: (p) => onProgress(0.6 + p * 0.35),
      );
      if (second != null) {
        final secondSize = await second.length();
        if (secondSize > 0 && secondSize < size) {
          best = second;
          size = secondSize;
        }
      }
    }
    onProgress(1);

    return CompressedVideo(
      file: best,
      size: size,
      originalSize: originalSize,
      fits: size <= maxBytes,
      duration: info.duration,
    );
  }

  /// ضغط افتراضي لـ720p قبل الرفع (قرار صاحب المشروع).
  ///
  /// الفرق عن [compressToFit]: ده مش بيستهدف حجم معين، بيستخدم سقف جودة
  /// ثابت (720p، 2 ميجابت/ثانية) فكل فيديو بيتبعت أخف — التوفير في النت
  /// والمساحة والتنزيل عند الطرف التاني، مش في تجنّب الرفض.
  ///
  /// بيرجع null لو الضغط نفسه فشل (بلاجن مش متاح / ملف غريب) — ساعتها
  /// اللي بينادي بيرفع الأصل، والإرسال ما بيفشلش أبدًا.
  Future<CompressedVideo?> compressTo720p({
    required File video,
    required void Function(double progress) onProgress,
  }) async {
    final originalSize = await video.length();
    VideoInfo info;
    try {
      info = await VideoCompressor.getMediaInfo(video.path);
    } catch (_) {
      return null;
    }
    final best = await _compress(
      video.path,
      videoBitrate: defaultVideoBitrate,
      maxShortSide: firstShortSide,
      onProgress: onProgress,
    );
    if (best == null) return null;
    final size = await best.length();
    onProgress(1);
    return CompressedVideo(
      file: best,
      size: size,
      originalSize: originalSize,
      fits: size <= originalSize,
      duration: info.duration,
    );
  }

  /// البِت ريت اللي يخلي الفيديو في الحجم المستهدف.
  ///
  /// الحساب مباشر: بايت في الثانية = البِت ريت ÷ ٨، فالبِت ريت الكلي =
  /// الحجم المستهدف × ٨ ÷ المدة، ونشيل منه الصوت. بنستهدف ٩٢٪ من الحد
  /// عشان فرق الإنكودر ما يعديش الحد.
  static int? bitrateFor({
    required Duration duration,
    required int maxBytes,
    required bool hasAudio,
    double fill = 0.92,
  }) {
    final seconds = duration.inMilliseconds / 1000;
    if (seconds <= 0 || maxBytes <= 0) return null;
    final total = (maxBytes * fill * 8) / seconds;
    final audio = hasAudio ? audioBitrate : 0;
    final video = (total - audio).round();
    if (video < minVideoBitrate) return minVideoBitrate;
    if (video > maxVideoBitrate) return maxVideoBitrate;
    return video;
  }

  /// دقة العرض المناسبة للبِت ريت: بِت ريت قليل مع 720p بيطلع مربعات،
  /// فبننزل لـ480p بدل ما نحط نفس البِت ريت على مقاس أكبر.
  static int shortSideFor(int videoBitrate) =>
      videoBitrate < 350000 ? fallbackShortSide : firstShortSide;

  /// ضغطة واحدة. بترجع الملف لو نجح، أو null.
  Future<File?> _compress(
    String path, {
    required int videoBitrate,
    required int maxShortSide,
    required void Function(double progress) onProgress,
  }) async {
    StreamSubscription<double>? progressSub;
    try {
      final task = VideoCompressor.compress(
        path,
        options: CompressOptions(
          maxShortSide: maxShortSide,
          videoBitrate: videoBitrate,
          maxFrameRate: 30,
          includeAudio: true,
        ),
      );
      progressSub = task.progress.listen((value) {
        if (value.isFinite) onProgress(value.clamp(0.0, 1.0));
      });
      final info = await task.result;
      final file = File(info.path);
      if (!await file.exists() || await file.length() == 0) return null;
      return file;
    } catch (_) {
      return null;
    } finally {
      await progressSub?.cancel();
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
