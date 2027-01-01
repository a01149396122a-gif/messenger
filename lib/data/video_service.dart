import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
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

  /// بِت ريت الفيديو الهدف (720p، 30 إطار). 1.1 ميجابت/ثانية ≈ 8.25 ميجا
  /// في الدقيقة — نص اللي كان (٢ ميجابت)، ولسه واضح على شاشة موبايل.
  ///
  /// ده **سقف** مش رقم ثابت: البِت ريت الفعلي =
  /// `min(ده، (بِت ريت الأصل − الصوت) × 0.85)`، فمفيش فيديو بيتعاد ترميزه
  /// ببِت ريت أعلى من اللي كان عليه.
  static const int targetVideoBitrate = 1100000;

  /// هامش الأمان: الناتج بيستهدف ٨٥٪ من بِت ريت الأصل، عشان الصوت وoverhead
  /// الحاوية وتفاوت VBR ما يطلعوش ملف أكبر من الأصل.
  static const double videoBitrateHeadroom = 0.85;

  /// تسامح «الفيديو كفاية كده»: بِت ريت الأصل لحد ١١٥٪ من الهدف.
  static const double efficientSlack = 1.15;

  /// أقل توفير يستاهل الانتظار (٢٠–٤٠ ثانية ترميز): ١٥٪ من حجم الملف.
  static const double minSavingFraction = 0.15;

  /// أقل من كده الضغط مش مستاهل: إعادة ترميز ملف صغير بتاخد وقت وبطارية
  /// من غير توفير محسوس. ومعاها شرط الدقة في [belowFloor].
  static const int compressFloor = 3 * 1024 * 1024;

  /// سقف معدل الفريمات في الضغط. الفيديو الأبطأ بيتساب زي ما هو (البلاجن
  /// بيسيب 24 إطار زي ما هي، وبينزّل 60 لـ30).
  static const int maxFrameRate = 30;

  /// أقصر ضلع في الصورة. الدوران متطبّق في [VideoInfo] فالعرض والارتفاع
  /// هما اللي بيتعرضوا فعلًا.
  static int shortSideOf(int width, int height) =>
      width < height ? width : height;

  /// الفيديو تحت أرضية الضغط؟ ملف صغير مقاسه صغير: إعادة ترميزه وقت
  /// وبطارية على الفاضي.
  ///
  /// المقاس لوحده مش مقياس: فيديو 1080p حجمه ٣ ميجا ومدته ٦٠ ثانية بِت
  /// ريته ٠.٤٢ ميجابت بس، وإجبار ترميزه بيوحّش الجودة بصفر مكسب. القرار
  /// الحقيقي في [alreadyEfficient] و[targetVideoBitrateFor] اللي بيقروا
  /// البِت ريت، والأرضية دي مجرد سقف سريع للحجم والمقاس مع بعض.
  static bool belowFloor({required int size, required int shortSide}) =>
      size <= compressFloor && shortSide <= firstShortSide;

  /// بِت ريت الأصل: من الملف لو بيقوله، وإلا من الحجم ÷ المدة.
  ///
  /// بعض الملفات (خصوصًا المسجّلة بكاميرا الجهاز) مش بتحط البِت ريت في
  /// الميتاداتا، وساعتها المتوسط من الحجم والمدة كفاية للحكم. الرقم ده
  /// **إجمالي** (فيديو + صوت) — لازم يتشال منه الصوت قبل أي مقارنة.
  static int? originalBitrateOf(VideoInfo info) {
    final stated = info.bitrate;
    if (stated != null && stated > 0) return stated;
    final seconds = info.duration.inMilliseconds / 1000;
    if (seconds <= 0 || info.fileSize <= 0) return null;
    return (info.fileSize * 8 / seconds).round();
  }

  /// الصوت المقدّر: البِت ريت اللي بيتشال من إجمالي الملف قبل ما نحسب
  /// بِت ريت الفيديو. الإنكودر بيعيد ترميز AAC بحوالي ٩٦ كيلوبت.
  static int audioBpsFor(bool hasAudio) => hasAudio ? audioBitrate : 0;

  /// الفيديو H.264 جوه MP4؟ دي التركيبة اللي بتتشغّل على كل حاجة، وأي حاجة
  /// تانية (HEVC، MOV) بتكمّل للضغط للتوافق حتى لو المكسب قليل.
  static bool isH264Mp4({required String path, String? videoMimeType}) {
    final mime = (videoMimeType ?? '').toLowerCase();
    if (mime != 'video/avc') return false;
    return path.toLowerCase().endsWith('.mp4');
  }

  /// الفيديو كفاية كده ومش مستاهل إعادة ترميز؟
  ///
  /// 720p أو أقل، ٣٠ إطار أو أقل، H.264/MP4، وبِت ريت الأصل قريب من الهدف
  /// (لحد ١٥٪ فوقه) — إعادة ترميزه بتنزّل حاجة بسيطة مش مستاهلة ٢٠–٤٠
  /// ثانية انتظار وخسارة جيل تاني من الضغط.
  static bool alreadyEfficient({
    required int shortSide,
    required double? frameRate,
    required bool isH264Mp4,
    required int sourceTotalBps,
    required bool hasAudio,
  }) {
    if (shortSide > firstShortSide) return false;
    // معدل فريمات مش معروف: منقدرش نأكّد إنه ≤ 30، فبنرمّز.
    if (frameRate == null || frameRate > maxFrameRate + 0.5) return false;
    if (!isH264Mp4) return false;
    final ceiling =
        (targetVideoBitrate + audioBpsFor(hasAudio)) * efficientSlack;
    return sourceTotalBps <= ceiling;
  }

  /// بِت ريت الفيديو اللي هيترمّز بيه، أو null لو الترميز مش مستاهل.
  ///
  /// الصوت بيتشال من الإجمالي الأول: لو بعتنا الإجمالي كـvideo bitrate،
  /// الصوت + overhead الحاوية + تفاوت VBR بيتضافوا فوقه والناتج يطلع
  /// أكبر من الأصل. وبعدها ٨٥٪ هامش أمان.
  static int? targetVideoBitrateFor({
    required int sourceTotalBps,
    required bool hasAudio,
    bool compatibilityTranscode = false,
  }) {
    final audio = audioBpsFor(hasAudio);
    final sourceVideo = sourceTotalBps - audio;
    if (sourceVideo <= 0) return null;
    final scaled = (sourceVideo * videoBitrateHeadroom).round();
    final target = scaled < targetVideoBitrate ? scaled : targetVideoBitrate;
    // أقل من كده الصورة بتتفكك مهما كان المقاس.
    if (target < minVideoBitrate) return null;
    // تحويل للتوافق (HEVC/MOV → H.264/MP4) بيكمّل حتى لو المكسب قليل.
    if (compatibilityTranscode) return target;
    final projected = target + audio;
    if (projected >= sourceTotalBps * (1 - minSavingFraction)) return null;
    return target;
  }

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

  /// خطّاف للاختبارات بس: بدل ما نسأل البلاجن عن معلومات الفيديو.
  /// الإنتاج مبيلمسهوش أبدًا (بيفضل null).
  @visibleForTesting
  static Future<VideoInfo?> Function(String path)? debugInfoReader;

  /// خطّاف للاختبارات بس: بدل ما نشغّل إنكودر الجهاز. بياخد مسار الفيديو
  /// والبِت ريت اللي كان هيتحط، وبيرجّع الملف الناتج.
  @visibleForTesting
  static Future<File?> Function(String path, int videoBitrate)? debugEncoder;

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
  /// ثابت (720p، [targetVideoBitrate]) فكل فيديو بيتبعت أخف — التوفير في
  /// النت والمساحة والتنزيل عند الطرف التاني، مش في تجنّب الرفض.
  ///
  /// بيرجع null وكلها معناها «ابعت الأصل»: البلاجن مش متاح أو الملف غريب،
  /// أو الفيديو تحت أرضية الضغط ([belowFloor])، أو كفاية كده
  /// ([alreadyEfficient])، أو الترميز مش هينزّل حجم يستاهل
  /// ([targetVideoBitrateFor]).
  Future<CompressedVideo?> compressTo720p({
    required File video,
    required void Function(double progress) onProgress,
  }) async {
    final originalSize = await video.length();
    final info = await _info(video.path);
    if (info == null) return null;

    final shortSide = shortSideOf(info.width, info.height);
    if (belowFloor(size: originalSize, shortSide: shortSide)) return null;

    // بِت ريت الأصل إجمالي (فيديو + صوت). من غير رقم منقدرش نحكم على
    // التوفير، فالأصل بيكسب.
    final sourceTotal = originalBitrateOf(info);
    if (sourceTotal == null) return null;

    final h264Mp4 =
        isH264Mp4(path: video.path, videoMimeType: info.videoMimeType);
    if (alreadyEfficient(
      shortSide: shortSide,
      frameRate: info.frameRate,
      isH264Mp4: h264Mp4,
      sourceTotalBps: sourceTotal,
      hasAudio: info.hasAudio,
    )) {
      return null;
    }

    final videoBitrate = targetVideoBitrateFor(
      sourceTotalBps: sourceTotal,
      hasAudio: info.hasAudio,
      compatibilityTranscode: !h264Mp4,
    );
    if (videoBitrate == null) return null;

    final best = await _compress(
      video.path,
      videoBitrate: videoBitrate,
      maxShortSide: firstShortSide,
      onProgress: onProgress,
      sourceLabel: '${info.width}x${info.height} '
          '${info.duration.inMilliseconds}ms ${info.fileSize}B '
          '${info.videoMimeType ?? 'unknown'} '
          '${info.frameRate?.toStringAsFixed(1) ?? '?'}fps',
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

  /// معلومات الفيديو من البلاجن، أو null لو مش قادر يقراها.
  ///
  /// [debugInfoReader] خطّاف للاختبارات بس: الاختبارات بتشتغل من غير جهاز
  /// (مفيش MediaCodec على الـCI)، فبتحط قراءة جاهزة بدل البلاجن.
  static Future<VideoInfo?> _info(String path) async {
    final override = debugInfoReader;
    if (override != null) return override(path);
    try {
      return await VideoCompressor.getMediaInfo(path);
    } catch (_) {
      return null;
    }
  }

  /// ضغطة واحدة. بترجع الملف لو نجح، أو null.
  ///
  /// [sourceLabel] بيوصف الأصل في اللوج لما الإنكودر يقع: من غيره الفشل
  /// بيعدي صامت ومنعرفش لو شريحة معينة (MediaTek/Infinix) هي اللي بتوقّع
  /// البلاجن.
  Future<File?> _compress(
    String path, {
    required int videoBitrate,
    required int maxShortSide,
    required void Function(double progress) onProgress,
    String? sourceLabel,
  }) async {
    final override = debugEncoder;
    if (override != null) return override(path, videoBitrate);
    StreamSubscription<double>? progressSub;
    try {
      final task = VideoCompressor.compress(
        path,
        options: CompressOptions(
          maxShortSide: maxShortSide,
          videoBitrate: videoBitrate,
          maxFrameRate: maxFrameRate,
          includeAudio: true,
        ),
      );
      progressSub = task.progress.listen((value) {
        if (value.isFinite) onProgress(value.clamp(0.0, 1.0));
      });
      final info = await task.result;
      final file = File(info.path);
      if (!await file.exists() || await file.length() == 0) {
        debugPrint('video compress: ناتج فاضي '
            'src=${sourceLabel ?? '?'} bitrate=$videoBitrate short=$maxShortSide');
        return null;
      }
      return file;
    } catch (error) {
      // Fail-open: الإرسال بيكمل بالأصل. اللوج هنا عشان نعرف مين بيفشل.
      debugPrint('video compress: فشل الإنكودر '
          'src=${sourceLabel ?? '?'} bitrate=$videoBitrate '
          'short=$maxShortSide error=$error');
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
