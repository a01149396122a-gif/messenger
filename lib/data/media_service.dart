import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show debugPrint, kIsWeb, visibleForTesting;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../design/numerals.dart';
import 'file_signature.dart';
import 'app_settings.dart';
import 'image_compressor.dart';
import 'image_thumbnail.dart';
import 'image_metadata_stripper.dart';
import 'media_cache.dart';
import 'media_storage.dart';
import 'video_media.dart';

/// نوع ملف مش مسموح في باكت chat-media.
///
/// الباكت عنده قائمة أنواع مسموحة من patch_022 (صور، صوت، PDF، Word، Excel،
/// نص). لو بعتنا نوع تاني — أو application/octet-stream زي ما كان بيحصل مع
/// أي امتداد مش معروف — الرفع بيترفض بـ 415. فبنسأل قبل الرفع، والرسالة
/// بتوصل للمستخدم بالعربي بدل خطأ شبكة غامض.
class UnsupportedMediaType implements Exception {
  const UnsupportedMediaType(this.name);
  final String name;
}

/// توقيع بديل الرفع في الاختبارات.
typedef MediaUploadOverride = Future<String> Function({
  required String chatId,
  required String uid,
  required PickedMedia media,
});

/// إيه اللي بيتعمل بصورة جاية من المعرض.
enum ImagePickPlan {
  /// تتفتح وبتتبعت زي ما هي.
  asIs,

  /// صيغة مش من قايمة الإرسال: بتتحوّل JPEG الأول.
  transcode,
}

/// صورة بصيغة فلاتر مش بيفكّها (HEIC/AVIF/…) والتحويل لـJPEG فشل.
///
/// رسالة واضحة للمستخدم أحسن من صورة مكسورة عنده أو عند الطرف التاني.
class ImageFormatUnsupported implements Exception {
  const ImageFormatUnsupported(this.name);
  final String name;

  String get message =>
      'الصورة دي مش بتتفتح — يمكن تكون تالفة أو بصيغة مش مدعومة. جرّب صورة تانية';
}

/// إذن الكاميرا مرفوض (أو مقفول نهائيًا) فالكاميرا مش هتفتح.
///
/// قبل كده الدالة كانت بترجع null — نفس نتيجة «المستخدم قفل الكاميرا من
/// غير ما يصوّر» — فزرار الكاميرا كان بيبان ميّت من غير أي رسالة.
class CameraPermissionDenied implements Exception {
  const CameraPermissionDenied();
}

/// ملف أكبر من حد العميل. حد الصوت/المستند في التطبيق ٢ جيجا حسب واتساب
/// Help Center؛ الـfunctions الحالية لسه ٢٥MB/٥٠MB (client-only هنا).
///
/// [limit] هو الحد اللي الملف اتقاس عليه (حد نوعه، مش أوسع سقف). من غيره
/// الرسالة كانت بتقول «٢٠٠ ميجا» لفيديو حدّه ١٥٠ — رقم غلط في وش المستخدم.
class MediaTooLarge implements Exception {
  const MediaTooLarge(this.size, {this.limit});

  final int size;
  final int? limit;
}

/// مرفق جاهز للرفع: الملف على الجهاز + بياناته.
class PickedMedia {
  const PickedMedia({
    required File file,
    required this.name,
    required this.mime,
    required this.size,
    this.isImage = false,
    this.isVideo = false,
    this.animated = false,
    this.width,
    this.height,
    this.originalSize,
  })  : localFile = file,
        bytes = null;

  PickedMedia.fromBytes({
    required Uint8List bytes,
    required this.name,
    required this.mime,
    this.isImage = false,
    this.isVideo = false,
    this.animated = false,
    this.width,
    this.height,
    this.originalSize,
  })  : bytes = bytes,
        size = bytes.lengthInBytes,
        localFile = null;

  final File? localFile;
  final Uint8List? bytes;
  File get file =>
      localFile ?? (throw StateError('Browser media has no local file'));
  final String name;
  final String mime;
  final int size;
  final bool isImage;

  /// فيديو: الحد بتاعه أكبر (١٥٠ ميجا لايف) وليه صورة مصغرة ومشغل.
  final bool isVideo;

  /// صورة متحركة (GIF): الضغط بيقتل الحركة، فبتتبعت زي ما هي، وبتتعرض
  /// في الشات بشارة «GIF» زي واتساب.
  final bool animated;
  final int? width;
  final int? height;

  /// حجم الأصل قبل الضغط (null = الملف مرفوع زي ما هو). بيتحفظ مع الرسالة
  /// عشان الفقاعة تعرض «اتوفر كذا» بشكل حقيقي مش تخمين.
  final int? originalSize;

  Map<String, dynamic> toMetadata(String path) => <String, dynamic>{
        'path': path,
        'name': name,
        'size': size,
        'mime': mime,
        if (animated) 'animated': true,
        if (width != null) 'width': width,
        if (height != null) 'height': height,
        if (originalSize != null) 'original_size': originalSize,
      };
}

/// صورة جاهزة للإرسال: الأصل، ونسخة مضغوطة لو الضغط وفّر فعلًا.
class PreparedImage {
  const PreparedImage({required this.original, this.compressed});

  final PickedMedia original;
  final PickedMedia? compressed;

  /// في نسخة أصغر نعرضها للمستخدم؟
  bool get hasSmaller => compressed != null && compressed!.size < original.size;

  /// اللي بيتبعت افتراضيًا: المضغوط لو موجود، وإلا الأصل.
  ///
  /// المضغوط بياخد `originalSize` بتاع الأصل عشان الفقاعة تعرض التوفير.
  PickedMedia get preferred {
    if (!hasSmaller) return original;
    final c = compressed!;
    if (c.localFile != null) {
      return PickedMedia(
        file: c.localFile!,
        name: c.name,
        mime: c.mime,
        size: c.size,
        isImage: c.isImage,
        isVideo: c.isVideo,
        width: c.width,
        height: c.height,
        originalSize: original.size,
      );
    }
    return PickedMedia.fromBytes(
      bytes: c.bytes!,
      name: c.name,
      mime: c.mime,
      isImage: c.isImage,
      isVideo: c.isVideo,
      width: c.width,
      height: c.height,
      originalSize: original.size,
    );
  }

  /// نسبة التوفير 0..1.
  double get savedFraction {
    if (!hasSmaller || original.size <= 0) return 0;
    final saved = (original.size - compressed!.size) / original.size;
    return saved <= 0 ? 0 : (saved > 1 ? 1 : saved);
  }
}

/// اختيار الصور والملفات، الضغط، الرفع، واللينكات الموقعة.
///
/// مسار الرفع إجباري: <chat_id>/<user_id>/<file> — ده اللي صلاحيات
/// التخزين في الداتابيز بتتحقق منه (أول مجلد = المحادثة، تاني = المستخدم).
/// أقصى وقت بنستنى فيه منتقي النظام. المنتقي حوار **نظام** (أو مدخل ملف
/// في المتصفح) مش ودجت: لو المستخدم قفله من غير ما يختار، أو المتصفح ما
/// بعتش حدث `change`، الـFuture بيفضل معلّق **للأبد** — وأي `await` عليه
/// بيسيب الشات في حالة انتظار والشريط السفلي ميت.
const Duration kPickerTimeout =
    Duration(seconds: 30); // design-lint: ok (مهلة، مش حركة)

class MediaService {
  MediaService._();

  static final MediaService instance = MediaService._();

  static const String bucket = 'chat-media';

  /// سقف الصورة الواحدة: ٢٠٠ ميجا (قرار صاحب المشروع 2026-12-25).
  ///
  /// نفس الرقم في `media-upload-url` و`media-verify` (جدول
  /// `supabase/functions/_shared/media_limits.ts`) — لو اتغيّر في واحد منهم
  /// لازم يتغيّر في الباقي، وإلا السيرفر بيرفض بعد ما البايتات تكون اتحوّلت
  /// كلها.
  static const int maxUploadBytes = 150 * 1024 * 1024;

  /// سقف **الخام** لأي صورة بتتاخد من الجهاز: ٥٠ ميجا.
  ///
  /// ده حارس أمان (ملف ضخم بيبلع ذاكرة وقت التحويل)، مش حد الإرسال. حد
  /// الإرسال ١٥ ميجا وبيتقاس على اللي بيترفع فعلًا بعد الضغط — صورة
  /// ٢٠ ميجا من موبايل حديث بتتصغّر لـ٢ وتتبعت عادي، ورفضها وقت الاختيار
  /// كان بيرفض صور كانت شغالة قبل ما الحد يتوحّد.
  static const int rawImageMaxBytes = 50 * 1024 * 1024;

  /// حد الصورة (وGIF) في الشات: ١٥ ميجا — نفس رقم السيرفر بالحرف.
  ///
  /// كان ٢٠٠ في العميل و١٥ في `_shared/media_limits.ts`: صورة ١٦ ميجا
  /// كانت بتعدّي الفحص المحلي، تترفع كلها، وبعدين السيرفر يرد ٤١٣ —
  /// المستخدم يستنى تحميل عشان ياخد رفض، والرسالة تطبع رقم مش في التطبيق.
  static const int imageMaxBytes = 15 * 1024 * 1024;

  /// حد الفيديو: ١٥٠ ميجا. أقل من الصورة عن قصد — السقفين مش رقم واحد.
  static const int maxVideoBytes = VideoMedia.maxBytes;

  /// حد الصوت (25 MiB) والمستند (50 MiB): المصدر هو
  /// `supabase/functions/_shared/media_limits.ts`؛ لازم قيم العميل والسيرفر
  /// تتغيّر معًا. راجعنا تطابقهما 2026-12-29.
  static const int audioMaxBytes = 25 * 1024 * 1024;
  static const int docMaxBytes = 50 * 1024 * 1024;
  static const int textMaxBytes = 5 * 1024 * 1024;

  /// سقف الصورة بالظبط مكتوب للمستخدم في الرسالة.
  static const int maxUploadMb = maxUploadBytes ~/ (1024 * 1024);

  /// الحد الخاص بالنوع. الصوت والمستند مطابقان لسقف السيرفر.
  ///
  /// ليه مش `startsWith('application/')`: السيرفر بيعرف PDF/Word/Excel بس،
  /// و`application/zip` عنده نوع مش معروف (١٥٠) مش مستند (٥٠).
  static const Map<String, int> limitsByMime = <String, int>{
    'image/jpeg': imageMaxBytes,
    'image/png': imageMaxBytes,
    'image/webp': imageMaxBytes,
    'image/gif': imageMaxBytes,
    'audio/mp4': audioMaxBytes,
    'audio/aac': audioMaxBytes,
    'audio/ogg': audioMaxBytes,
    'audio/mpeg': audioMaxBytes,
    'application/pdf': docMaxBytes,
    'application/msword': docMaxBytes,
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document':
        docMaxBytes,
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet':
        docMaxBytes,
    'text/plain': textMaxBytes,
    'video/mp4': maxVideoBytes,
    'video/quicktime': maxVideoBytes,
    'video/x-m4v': maxVideoBytes,
    'video/webm': maxVideoBytes,
  };

  static int limitFor({String? mime, bool isVideo = false}) {
    if (isVideo || VideoMedia.isVideoMime(mime)) return maxVideoBytes;
    final String type = (mime ?? '').split(';').first.trim().toLowerCase();
    return limitsByMime[type] ?? maxUploadBytes;
  }

  /// هل الخطأ معناه «الملف أكبر من الحد»؟
  ///
  /// ده **فشل دائم**: إعادة المحاولة بنفس الملف هتفشل بنفس الشكل كل مرة،
  /// وبتاكل بطارية وداتا على الفاضي. عكس [isTransient]-style أخطاء
  /// الشبكة، ده بيطلع من الطابور ويتعلّم، مش بيتأجل.
  static bool isTooLargeError(Object error) {
    if (error is MediaTooLarge) return true;
    if (error is StorageException) {
      if (error.statusCode == '413') return true;
      final message = error.message.toLowerCase();
      if (message.contains('payload too large') ||
          message.contains('entity too large') ||
          message.contains('maximum allowed size') ||
          message.contains('exceeded the maximum')) {
        return true;
      }
    }
    return false;
  }

  final ImagePicker _picker = ImagePicker();

  /// اختيار صورة من المعرض — زي ما هي من الجهاز.
  ///
  /// الضغط **مش** هنا: الشات بيعرض للمستخدم الحجم قبل وبعد ويخليه يختار
  /// ([prepareImageForSend])، والشاشات التانية اللي محتاجة مقاس معين
  /// (صورة البروفايل، صورة الجروب) بتقص وتضغط بنفسها.
  Future<PickedMedia?> pickImage({bool camera = false}) async {
    if (camera) {
      final hook = debugCameraPicker;
      if (hook != null) return hook(video: false);
    } else {
      // نفس توافق `pickGalleryMediaMulti`: زر «المعرض» بيمشي على
      // `pickImage`، واختبارات الودجت بتحط `debugGalleryPicker` — من غير
      // السطر ده الاختيار بيروح للبلجن الأصلي ويرمي في التست، فالتست
      // بيفشل بسبب الهارنس مش بسبب الشاشة.
      final hook = debugGalleryPicker;
      if (hook != null) return hook();
    }
    final picked = await _picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
    );
    if (picked == null) return null;
    return imageFromXFile(picked);
  }

  /// صورة جاية من المنتقي (معرض أو كاميرا) بقت [PickedMedia] جاهزة للإرسال.
  @visibleForTesting
  Future<PickedMedia?> imageFromXFile(XFile picked) async {
    // GIF: البايتات بتتبعت زي ما هي (التحويل بيضيّع الأنيميشن)، فبيتعلم
    // هنا عشان الشات يعرف يمنع الضغط ويعرض شارة «GIF».
    final bool animated = extensionOf(picked.name) == 'gif';
    if (kIsWeb) {
      final mime = _mimeOf(picked.name);
      if (mime == null || !mime.startsWith('image/')) {
        throw UnsupportedMediaType(picked.name);
      }
      final size = await picked.length();
      final int imageLimit = limitFor(mime: mime, isVideo: false);
      if (size > imageLimit) {
        throw MediaTooLarge(size, limit: imageLimit);
      }
      return PickedMedia.fromBytes(
        bytes: await picked.readAsBytes(),
        name: picked.name,
        mime: mime,
        isImage: true,
        animated: animated,
      );
    }

    final file = File(picked.path);
    final plan = planForImageName(picked.name);
    if (plan == ImagePickPlan.transcode) {
      // صيغة مش من قايمة الإرسال (HEIC/HEIF/AVIF/BMP/TIFF أو اسم من غير
      // امتداد). موبايلات كتير بتصور HEIC، وفلاتر مش بيفك ترميزه — فلو
      // بعتناها بنوع JPEG الطرف التاني بيشوف صورة مكسورة. بنحوّلها هنا.
      // الحجم الأول قبل التحويل: HEIC كبير كان بيتحوّل JPEG على الفاضي
      // وبعدين upload() يرفضه.
      final originalSize = await file.length();
      // **الترتيب مقصود: فحص أمان على الخام → تحويل → فحص الحد على الناتج.**
      // الخام بيتقاس بسقف الخام (٥٠) مش بحد الإرسال: HEIC ٢٠ ميجا من موبايل
      // حديث بيتحوّل JPEG ٣ ميجا، ورفضه بحد الـ١٥ كان بيرفض صورة سليمة.
      // واللي بيترفع فعلًا هو الناتج، فالناتج هو اللي بيتقاس بـ`imageMaxBytes`.
      if (originalSize > rawImageMaxBytes) {
        throw MediaTooLarge(originalSize, limit: rawImageMaxBytes);
      }
      // (الصورة قبل التحويل حدها الأقصى العام: التحويل بيصغّرها.)
      final converted = await ImageCompressor.toJpeg(
        file: file,
        name: picked.name,
      );
      if (converted == null || converted.file == null) {
        throw ImageFormatUnsupported(picked.name);
      }
      if (converted.size > imageMaxBytes) {
        // الملف المحوّل في مجلد مؤقت: من غير الحذف بيفضل ميناورة على القرص.
        try {
          final out = converted.file;
          if (out != null && await out.exists()) await out.delete();
        } catch (_) {
          // اتمسح خلاص
        }
        throw MediaTooLarge(converted.size, limit: imageMaxBytes);
      }
      final stamp = DateTime.now().millisecondsSinceEpoch;
      return PickedMedia(
        file: converted.file!,
        name: 'صورة_$stamp.jpg',
        mime: 'image/jpeg',
        size: converted.size,
        isImage: true,
        animated: animated,
      );
    }
    // GIF بقى نوع مسموح في `media-upload-url` (image/gif في
    // `_shared/media_limits.ts`)، فبيتبعت بنوعه الحقيقي وامتداده .gif من
    // غير تحويل — التحويل لـJPEG بيضيّع الأنيميشن.
    final mime = _mimeOf(picked.name) ?? 'image/jpeg';
    final size = await file.length();
    // GIF مش بيتضغط (إعادة الترميز بتضيّع الأنيميشن)، فحد الإرسال هو اللي
    // بيتطبق عليه وقت الاختيار. الصورة الساكنة بتتقاس بسقف الخام هنا،
    // وحد الـ١٥ بيتطبق على الناتج بعد الضغط.
    final int imageLimit = animated ? imageMaxBytes : rawImageMaxBytes;
    if (size > imageLimit) throw MediaTooLarge(size, limit: imageLimit);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final String ext = switch (mime) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      _ => 'jpg',
    };
    return PickedMedia(
      file: file,
      name: 'صورة_$stamp.$ext',
      mime: mime,
      size: size,
      isImage: true,
      animated: animated,
    );
  }

  /// إيه اللي نعمله بصورة جاية من المعرض؟
  ///
  /// الصيغ اللي فلاتر بيفكّها وبيبعتها التطبيق زي ما هي بتعدي، والباقي
  /// بيتحوّل JPEG قبل الرفع. GIF بيتساب بنوعه وامتداده عشان الأنيميشن
  /// يفضل شغال، والباكت بقى يقبله.
  static ImagePickPlan planForImageName(String name) {
    final ext = extensionOf(name);
    switch (ext) {
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'webp':
      case 'gif':
        return ImagePickPlan.asIs;
      default:
        return ImagePickPlan.transcode;
    }
  }

  /// الامتداد بحروف صغيرة، من غير نقطة (فاضي لو مفيش امتداد).
  static String extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  /// اسم الملف بعد ما نضمن إنه بينتهي بالامتداد الصح.
  ///
  /// اسم بينتهي بنقطة (`report.`) كان بيطلع `report..pdf` بنقطتين.
  static String _withExtension(String name, String ext) {
    final trimmed =
        name.endsWith('.') ? name.substring(0, name.length - 1) : name;
    return '$trimmed.$ext';
  }

  /// مقاس الصورة قبل الإرسال: من اللي معانا في [PickedMedia]، وإلا من
  /// هيدر الملف. بيرجّع null لو مش عارفين — ساعتها بنضغط زي الأول.
  Future<({int width, int height})?> _sendDims(PickedMedia media) async {
    final int? width = media.width;
    final int? height = media.height;
    if (width != null && height != null && width > 0 && height > 0) {
      return (width: width, height: height);
    }
    final File? file = media.localFile;
    if (file == null) return null;
    return ImageThumbnail.dimensionsOf(file);
  }

  /// هل البيانات دي بتتفك كصورة فعلًا؟
  ///
  /// الامتداد والتوقيع مش دليل على صورة سليمة: ملف `.jpg` اتقطع في النص
  /// بيعدّي الاتنين، ويتحسب `isImage`، ويترفع — والطرف التاني بيشوف مربع
  /// مكسور. بنقرا هيدر الصورة بس ([ui.ImageDescriptor])، رخيص ومش بيفك
  /// البكسلات كلها.
  static Future<bool> imageDecodes(PickedMedia media) async {
    final File? file = media.localFile;
    if (file != null) {
      final ({int width, int height})? dims =
          await ImageThumbnail.dimensionsOf(file);
      return dims != null && dims.width > 0 && dims.height > 0;
    }
    final Uint8List? bytes = media.bytes;
    if (bytes == null || bytes.isEmpty) return false;
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      return descriptor.width > 0 && descriptor.height > 0;
    } on UnsupportedError {
      // منصة مش بتدعم قراءة الهيدر: مش بنمنع الرفع بسبب كده.
      return true;
    } catch (_) {
      return false;
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  /// نسخة مضغوطة من الصورة + الأصل، عشان المستخدم يختار.
  ///
  /// بيرجع الأصل بس لو الضغط مش متاح أو مش مستاهل (صورة صغيرة أصلاً) أو
  /// فشل/اتأخر — الإرسال ما بيقفش بسبب الضغط أبدًا.
  /// أقصى ضلع للصورة المبعوتة، وجودة WebP بتاعتها.
  ///
  /// ١٦٠٠ كفاية لشاشة موبايل ٣x مع تكبير بسيط، وأقل من ١٤٤٠ + ٧٠ اللي كان
  /// قبل كده في الحجم والوقت. الصور الأصغر من [sendMaxEdge] مش بتتلمس خالص:
  /// إعادة ترميز صورة ٨٠٠px بتوحّشها من غير توفير محسوس.
  static const int sendMaxEdge = 1600;
  static const int sendQuality = 80;

  Future<PreparedImage> prepareImageForSend(PickedMedia original) async {
    if (!original.isImage) return PreparedImage(original: original);
    // «ابعت الصور بالجودة الأصلية»: الضغط بيقف خالص مش بس بيتلغى بعدين.
    if (AppSettings.instance.imageOriginalQuality.value) {
      return PreparedImage(original: original);
    }
    try {
      // صورة صغيرة أصلاً (تحت أرضية الضغط): مفيش تصغير ومفيش إعادة ترميز،
      // ومن غير ما نقرا المقاس من القرص.
      if (original.size <= ImageCompressor.smallFloor) {
        return PreparedImage(original: original);
      }
      // صورة أصغر من الحد: مفيش تصغير ومفيش إعادة ترميز. قراءة المقاس
      // بمهلة قصيرة: لو مش قادرين نقراه، بنكمّل بالضغط العادي بدل ما
      // الإرسال يستنى.
      final ({int width, int height})? dims = await _sendDims(original).timeout(
        const Duration(
            milliseconds: 600), // design-lint: ok (مهلة قراءة المقاس، مش حركة)
        onTimeout: () => null,
      );
      if (dims != null) {
        final int longest = dims.width > dims.height ? dims.width : dims.height;
        if (longest > 0 && longest <= sendMaxEdge) {
          return PreparedImage(original: original);
        }
      }
      final hook = debugCompress;
      final compressed = hook != null
          ? await hook(original)
          : original.localFile != null
              ? await ImageCompressor.compressFile(
                  file: original.localFile!,
                  name: original.name,
                  mime: original.mime,
                  size: original.size,
                  maxEdge: sendMaxEdge,
                  quality: sendQuality,
                )
              : (original.bytes != null
                  ? await ImageCompressor.compressBytes(
                      bytes: original.bytes!,
                      name: original.name,
                      mime: original.mime,
                      maxEdge: sendMaxEdge,
                      quality: sendQuality / 100,
                    )
                  : null);
      if (compressed == null) return PreparedImage(original: original);
      // إنكودر رجّع صفر بايت أو نسخة من غير بيانات: الأصل هو اللي يتبعت.
      // قبل كده كان ممكن يتبعت ملف فاضي ويوصل للطرف التاني مكسور.
      final bool noBytes = compressed.size <= 0 ||
          (compressed.file == null &&
              (compressed.bytes == null || compressed.bytes!.isEmpty));
      if (noBytes) return PreparedImage(original: original);
      final media = compressed.file != null
          ? PickedMedia(
              file: compressed.file!,
              name: compressed.name,
              mime: compressed.mime,
              size: compressed.size,
              isImage: true,
              width: compressed.width,
              height: compressed.height,
              originalSize: original.size,
            )
          : PickedMedia.fromBytes(
              bytes: compressed.bytes!,
              name: compressed.name,
              mime: compressed.mime,
              isImage: true,
              width: compressed.width,
              height: compressed.height,
              originalSize: original.size,
            );
      return PreparedImage(original: original, compressed: media);
    } catch (_) {
      return PreparedImage(original: original);
    }
  }

  /// الامتدادات المسموحة — نفس قائمة الباكت في patch_022 بالظبط.
  /// لو أضفت نوع هناك، زوده هنا، وإلا الرفع هيفشل بـ 415.
  static const List<String> allowedExtensions = <String>[
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'pdf',
    'txt',
    'doc',
    'docx',
    'xlsx',
    'mp3',
    'm4a',
    'aac',
    'ogg',
    'mp4',
    'mov',
    'm4v',
    'webm',
  ];

  Future<PickedMedia?> pickFile() async {
    final files = await pickFiles(multiple: false);
    return files.isEmpty ? null : files.first;
  }

  /// اختيار ملفات من الجهاز — متعدد افتراضيًا، وكل ملف بنفس قواعد [pickFile]
  /// بالظبط (النوع من الامتداد أو من البايتات، والاسم بياخد الامتداد الصح،
  /// والحجم بيتفحص قبل الرفع).
  ///
  /// [multiple] false بيرجّع الاختيار القديم (ملف واحد) — بيستخدمه أي مسار
  /// مش جاهز لدفعة.
  Future<List<PickedMedia>> pickFiles({bool multiple = true}) async {
    // خطّاف الاختبار: منتقي المستندات native (file_picker) ومش بيتحط في
    // تست. الحقن بيوقف عند الاختيار بس — بيرجّع [PlatformFile] خام زي
    // اللي المنتقي بيرجّعه، وبعدها نفس المسار الحقيقي: النوع من الامتداد
    // أو من البايتات، الاسم، فحص الحجم، وبعده الرفع والإرسال.
    final hook = debugDocumentPicker;
    final List<PlatformFile> files;
    if (hook != null) {
      files = await hook(multiple) ?? const <PlatformFile>[];
    } else {
      // بنفلتر من الواجهة نفسها كمان، مش بس في الرفع.
      final result = await FilePicker.platform.pickFiles(
        withData: false,
        withReadStream: kIsWeb,
        allowMultiple: multiple,
        type: FileType.custom,
        allowedExtensions: allowedExtensions,
      );
      files = result?.files ?? const <PlatformFile>[];
    }
    final out = <PickedMedia>[];
    Object? lastError;
    StackTrace? lastStack;
    for (final picked in files) {
      try {
        final media = await _fromPickedFile(picked);
        if (media != null) out.add(media);
      } catch (error, stack) {
        lastError = error;
        lastStack = stack;
      }
    }
    if (out.isEmpty && lastError != null) {
      Error.throwWithStackTrace(lastError, lastStack!);
    }
    return out;
  }

  /// ملف واحد من مدير الملفات على مسار نوعه.
  Future<PickedMedia?> _fromPickedFile(PlatformFile picked) async {
    if (kIsWeb) {
      var mime = _mimeOf(picked.name);
      final isVideo = VideoMedia.mimeFor(picked.name) != null;
      final maxBytes = limitFor(mime: mime, isVideo: isVideo);
      if (picked.size > maxBytes) {
        throw MediaTooLarge(picked.size, limit: maxBytes);
      }
      final stream = picked.readStream;
      if (stream == null) return null;
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in stream) {
        if (bytes.length + chunk.length > maxBytes) {
          throw MediaTooLarge(bytes.length + chunk.length, limit: maxBytes);
        }
        bytes.add(chunk);
      }
      final data = bytes.takeBytes();
      var name = picked.name;
      if (mime == null) {
        mime = mimeFromSignature(_headOf(data), tail: _tailOf(data));
        if (mime == null || !extensionForMime.containsKey(mime)) {
          throw UnsupportedMediaType(picked.name);
        }
        name = _nameWithExtension(picked.name, mime);
      }
      return PickedMedia.fromBytes(
        bytes: data,
        name: name,
        mime: mime,
        isImage: mime.startsWith('image/'),
        isVideo: isVideo || VideoMedia.isVideoMime(mime),
      );
    }
    final path = picked.path;
    if (path == null) return null;

    final file = File(path);
    final size = await file.length();
    var mime = _mimeOf(picked.name);
    var name = picked.name;
    if (mime == null) {
      // مدير الملفات بيرجّع أسماء من غير امتداد (`report`) أو بامتداد
      // غلط. قبل كده كان بيترفض، والملف سليم. النوع من البايتات، والاسم
      // بياخد الامتداد الصح عشان يتفتح عند المستلم.
      // Excel/PowerPoint القديم (OLE) بيتقرا application/msword (نفس
      // التوقيع)، فكان بيتبعت ملف xls باسم doc. xlsm/pptm مش هنا: دول
      // OOXML (zip) وبيمشوا في فرع zip مع docx/xlsx.
      const Set<String> legacyOffice = <String>{'xls', 'ppt'};
      if (legacyOffice.contains(extensionOf(picked.name))) {
        throw UnsupportedMediaType(picked.name);
      }
      mime = await _sniffFile(file);
      if (mime == null || !extensionForMime.containsKey(mime)) {
        throw UnsupportedMediaType(picked.name);
      }
      name = _nameWithExtension(picked.name, mime);
    }
    // النوع لازم يتبعت: من غيره prepareImageForSend بتتخطّى الضغط لأن
    // isImage == false، وأي كود بيعتمد على isVideo بيشوف الفيديو ملف عادي.
    return PickedMedia(
      file: file,
      name: name,
      mime: mime,
      size: size,
      isImage: mime.startsWith('image/'),
      isVideo: VideoMedia.isVideoMime(mime),
    );
  }

  /// نوع الملف من بايتاته (أول ٤ كيلو وآخر ٤ كيلو).
  static Future<String?> _sniffFile(File file) async {
    try {
      final length = await file.length();
      if (length <= 0) return null;
      final head = await _readRange(file, 0, signatureHeadBytes);
      final tail = length > signatureHeadBytes
          ? await _readRange(
              file,
              length - signatureTailBytes,
              signatureTailBytes,
            )
          : null;
      return mimeFromSignature(head, tail: tail);
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List> _readRange(File file, int start, int count) async {
    final handle = await file.open();
    try {
      await handle.setPosition(start < 0 ? 0 : start);
      final read = await handle.read(count);
      return Uint8List.fromList(read);
    } finally {
      await handle.close();
    }
  }

  static Uint8List _headOf(Uint8List bytes) =>
      bytes.length <= signatureHeadBytes
          ? bytes
          : Uint8List.sublistView(bytes, 0, signatureHeadBytes);

  static Uint8List? _tailOf(Uint8List bytes) =>
      bytes.length <= signatureTailBytes
          ? null
          : Uint8List.sublistView(bytes, bytes.length - signatureTailBytes);

  /// اسم بامتداد صح لو الاسم الأصلي من غير امتداد أو بامتداد مش معروف.
  static String _nameWithExtension(String name, String mime) {
    final ext = extensionForMime[mime];
    if (ext == null) return name;
    if (allowedExtensions.contains(extensionOf(name))) return name;
    final current = extensionOf(name);
    final base = current.isEmpty
        ? name
        : name.substring(0, name.length - current.length - 1);
    return _withExtension(base, ext);
  }

  /// نوع الملف من امتداده — ولازم يبقى نوع من القائمة المسموحة،
  /// مش application/octet-stream.
  String? _mimeOf(String name) {
    final dot = name.lastIndexOf('.');
    final ext = dot >= 0 ? name.substring(dot + 1).toLowerCase() : '';
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'pdf':
        return 'application/pdf';
      case 'txt':
        return 'text/plain';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'mp3':
        return 'audio/mpeg';
      case 'm4a':
        return 'audio/mp4';
      case 'aac':
        return 'audio/aac';
      case 'ogg':
        return 'audio/ogg';
      default:
        // الفيديو ليه منطق مستقل (حد أكبر + صورة مصغرة + مشغل).
        final video = VideoMedia.mimeFor(name);
        if (video != null) return video;
        // zip / xls / أي حاجة تانية: الباكت بيرفضها، فبنرفضها هنا برسالة
        // مفهومة بدل 415 من السيرفر.
        return null;
    }
  }

  /// اختيار فيديو من المعرض أو تصويره بالكاميرا.
  ///
  /// التصوير بيمشي على كاميرا النظام، فمفيش إذن كاميرا في التطبيق نفسه
  /// (ومفيش `CAMERA` في المانيفست) — نفس أسلوب الصور.
  Future<PickedMedia?> pickVideo({bool camera = false}) async {
    if (camera) {
      final hook = debugCameraPicker;
      if (hook != null) return hook(video: true);
    }
    final picked = await _picker.pickVideo(
      source: camera ? ImageSource.camera : ImageSource.gallery,
    );
    if (picked == null) return null;
    return _videoFromXFile(picked);
  }

  /// اختيار صورة أو فيديو من المعرض في منتقي واحد — زي «المعرض» في واتساب.
  ///
  /// النوع بيتعرف من امتداد الملف: الفيديو بيمشي على مسار الفيديو (مصغرة
  /// ومدة ومشغل)، وأي حاجة تانية بتتعامل كصورة بنفس منطق [pickImage]
  /// (تحويل HEIC، فحص الحجم، الاسم النضيف).
  Future<PickedMedia?> pickGalleryMedia() async {
    final hook = debugGalleryPicker;
    if (hook != null) return hook();
    final picked = await _picker.pickMedia();
    if (picked == null) return null;
    return _fromGalleryXFile(picked);
  }

  /// اختيار **متعدد** من المعرض: صور وفيديو ومستندات في اختيار واحد، زي
  /// واتساب.
  ///
  /// قبل كده المنتقي كان `pickMedia()` (ملف واحد بس) ومفيش `allowMultiple`
  /// في المشروع كله، فالمستخدم اللي عايز يبعت ٣ صور كان بيعيد الخطوة ٣
  /// مرات. كل ملف راجع بيمشي على مسار نوعه، والإرسال بيتنفّذ على كلهم في
  /// `ChatScreen._sendPickedBatch` — مش على أول واحد.
  Future<List<PickedMedia>> pickGalleryMediaMulti() async {
    final hook = debugGalleryMultiPicker;
    if (hook != null) return hook();
    // التوافق: التستات القديمة بتعمل stub لـ[debugGalleryPicker] (اختيار
    // ملف واحد). من غير السطر ده الاختيار بيرجع فاضي في كل تست بيستخدم
    // الـhook القديم، فالتست بيفشل بسبب إن مفيش ملف اتختار — مش بسبب
    // سلوك الشاشة.
    final single = debugGalleryPicker;
    if (single != null) {
      final one = await single();
      return one == null ? const <PickedMedia>[] : <PickedMedia>[one];
    }
    final List<XFile> picked;
    try {
      picked = await _picker.pickMultipleMedia();
    } on UnimplementedError {
      // منصة مفيهاش اختيار مخلوط (صور + فيديو): بنرجع للصور المتعددة
      // بدل ما الاختيار يفشل خالص.
      final images = await _picker.pickMultiImage();
      return _mapGalleryFiles(images);
    }
    return _mapGalleryFiles(picked);
  }

  /// تحويل ملفات المنتقي لميديا جاهزة للإرسال.
  ///
  /// ملف واحد مش مدعوم (نوع غريب أو تحويل فشل) ما بيفشّلش الاختيار كله:
  /// بيتشال والباقي بيكمّل. ولو **كلهم** فشلوا، الخطأ بيطلع للمستخدم
  /// برسالته زي ما هي.
  @visibleForTesting
  Future<List<PickedMedia>> _mapGalleryFiles(List<XFile> files) async {
    final out = <PickedMedia>[];
    Object? lastError;
    StackTrace? lastStack;
    for (final file in files) {
      try {
        final media = await _fromGalleryXFile(file);
        if (media != null) out.add(media);
      } catch (error, stack) {
        lastError = error;
        lastStack = stack;
      }
    }
    if (out.isEmpty && lastError != null) {
      Error.throwWithStackTrace(lastError, lastStack!);
    }
    return out;
  }

  /// ملف واحد من المنتقي على مسار نوعه.
  ///
  /// مش صورة ولا فيديو: منتقي النظام بيرجّع مستندات كمان (PDF وWord
  /// وExcel، وعلى الويب أي ملف). قبل كده كانوا بيروحوا لمسار الصورة
  /// ويرموا `UnsupportedMediaType`، فالمستخدم ما كانش عنده أي طريقة
  /// يبعت مستند: «النوع ده مش مدعوم. المسموح: صور وفيديو».
  Future<PickedMedia?> _fromGalleryXFile(XFile picked) async {
    if (VideoMedia.mimeFor(picked.name) != null) return _videoFromXFile(picked);
    final String? guessed = _mimeOf(picked.name);
    if (guessed == null || !guessed.startsWith('image/')) {
      return documentFromGalleryXFile(picked);
    }
    return imageFromXFile(picked);
  }

  /// مستند جاي من منتقي الوسائط: نفس قواعد [pickFile] بالظبط — النوع من
  /// الامتداد أو من بايتات الملف، والاسم بياخد الامتداد الصح، والحجم
  /// بيتفحص قبل أي رفع.
  @visibleForTesting
  Future<PickedMedia> documentFromGalleryXFile(XFile picked) async {
    if (kIsWeb) {
      final Uint8List bytes = await picked.readAsBytes();
      var mime = _mimeOf(picked.name);
      var name = picked.name;
      if (mime == null) {
        mime = mimeFromSignature(_headOf(bytes), tail: _tailOf(bytes));
        if (mime == null || !extensionForMime.containsKey(mime)) {
          throw UnsupportedMediaType(picked.name);
        }
        name = _nameWithExtension(picked.name, mime);
      }
      final bool isVideo = VideoMedia.isVideoMime(mime);
      final int bytesLimit = limitFor(mime: mime, isVideo: isVideo);
      if (bytes.lengthInBytes > bytesLimit) {
        throw MediaTooLarge(bytes.lengthInBytes, limit: bytesLimit);
      }
      return PickedMedia.fromBytes(
        bytes: bytes,
        name: name,
        mime: mime,
        isImage: mime.startsWith('image/'),
        isVideo: isVideo,
      );
    }
    final File file = File(picked.path);
    final int size = await file.length();
    var mime = _mimeOf(picked.name);
    var name = picked.name;
    if (mime == null) {
      mime = await _sniffFile(file);
      if (mime == null || !extensionForMime.containsKey(mime)) {
        throw UnsupportedMediaType(picked.name);
      }
      name = _nameWithExtension(picked.name, mime);
    }
    final bool isVideo = VideoMedia.isVideoMime(mime);
    final int fileLimit = limitFor(mime: mime, isVideo: isVideo);
    if (size > fileLimit) throw MediaTooLarge(size, limit: fileLimit);
    return PickedMedia(
      file: file,
      name: name,
      mime: mime,
      size: size,
      isImage: mime.startsWith('image/'),
      isVideo: isVideo,
    );
  }

  /// فيديو جاي من المنتقي بقت [PickedMedia] جاهزة للإرسال.
  Future<PickedMedia?> _videoFromXFile(XFile picked) async {
    if (kIsWeb) {
      final mime = VideoMedia.mimeFor(picked.name);
      if (mime == null) throw UnsupportedMediaType(picked.name);
      final size = await picked.length();
      if (size > maxVideoBytes) throw MediaTooLarge(size, limit: maxVideoBytes);
      return PickedMedia.fromBytes(
        bytes: await picked.readAsBytes(),
        name: picked.name,
        mime: mime,
        isVideo: true,
      );
    }

    final file = File(picked.path);
    final name = _videoName(picked.path);
    final mime = VideoMedia.mimeFor(name);
    if (mime == null) throw UnsupportedMediaType(name);

    return PickedMedia(
      file: file,
      name: name,
      mime: mime,
      size: await file.length(),
      isVideo: true,
    );
  }

  /// اسم لطيف للفيديو بدل مسار الكاميرا المؤقت.
  String _videoName(String path) {
    final last = path.split('/').last;
    final dot = last.lastIndexOf('.');
    final ext = dot >= 0 ? last.substring(dot + 1).toLowerCase() : 'mp4';
    final stamp = DateTime.now().millisecondsSinceEpoch;
    return 'فيديو_$stamp.$ext';
  }

  /// بيرفع الملف ويرجع المسار جوه الباكت.
  ///
  /// بيفحص الحجم قبل أي رفع: الملف اللي عدّى حد الباكت مش هيتبعت، وبيترمي
  /// [MediaTooLarge] بدل ما نستنى 413 بعد ما البايتات تروح كلها.
  ///
  /// [onProgress] نسبة **بايتات حقيقية** من 0 لـ1، مش تقدير: على الويب
  /// XHR بيبلّغ `upload.progress`، وعلى الموبايل بنعدّ البايتات اللي
  /// بتعدّي في الستريم. بيتنادى بـ0 قبل أول بايت (عشان الشريط يبقى محدد
  /// من أول لحظة مش indeterminate) وبـ1 بعد ما السيرفر يأكّد الحجم في
  /// media-verify.
  /// للتجربة: بديل لرفع الملف الحقيقي (من غير شبكة ولا باكت).
  ///
  /// نفس فكرة `MediaCache.debugStorage`: الاختبارات بتقدر تتحكم في نتيجة
  /// الرفع من غير ما تلمس الشبكة.
  @visibleForTesting
  static MediaUploadOverride? debugUpload;

  /// خطّاف اختبار: بديل الضغط (إنكودر النظام مش موجود في `flutter test`).
  @visibleForTesting
  static Future<CompressedImage?> Function(PickedMedia media)? debugCompress;

  /// خطّاف اختبار: بديل منتقي «المعرض» (صور وفيديو) من غير منتقي النظام.
  @visibleForTesting
  static Future<PickedMedia?> Function()? debugGalleryPicker;

  /// خطّاف اختبار: بديل المنتقي المتعدد (اختيار أكتر من ملف مرة واحدة).
  @visibleForTesting
  static Future<List<PickedMedia>> Function()? debugGalleryMultiPicker;

  /// خطّاف اختبار: بديل منتقي **المستندات** (ملفات من الجهاز).
  ///
  /// `FilePicker` native على أندرويد وسطح المكتب، والأتمتة ما بتوصلهوش.
  /// الخطّاف بيرجّع [PlatformFile] خام — نفس اللي المنتقي بيرجّعه — وبعدها
  /// [pickFiles] بيكمّل على المسار الحقيقي: النوع من الامتداد أو من
  /// البايتات، الاسم النضيف، فحص الحجم، والرفع. يعني التست بيثبت السلوك،
  /// مش إن الخطّاف اتنادى.
  @visibleForTesting
  static Future<List<PlatformFile>?> Function(bool multiple)?
      debugDocumentPicker;

  /// خطّاف اختبار: بديل كاميرا النظام، للصورة أو للفيديو.
  @visibleForTesting
  static Future<PickedMedia?> Function({required bool video})?
      debugCameraPicker;

  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  }) async {
    cancel?.throwIfCancelled();
    // الباب الأخير قبل الشبكة: أي صورة بتعدّي من هنا بتتجرّد من
    // ميتاداتاها، حتى لو جاية من مسار بيعدّي الضغط — مفتاح «الجودة
    // الأصلية»، أو صورة مبعوتة كمستند، أو مسار الويب. الفحص في
    // `ImageCompressor` لوحده مش كافي لأنه مش كل الرفعات بتعدّي عليه.
    // التجريد idempotent، فالتطبيق التاني مش بيضر (وبيرجع null لو مفيش
    // حاجة تتشال).
    PickedMedia payload = media;
    File? strippedTemp;
    final PickedMedia? clean = await _withoutMetadata(media);
    if (clean != null) {
      payload = clean;
      strippedTemp = clean.localFile;
    }
    try {
      final override = debugUpload;
      if (override != null) {
        return await override(chatId: chatId, uid: uid, media: payload);
      }
      // الباب الأخير قبل الشبكة: صورة مش بتتفك مش بتترفع. قبل كده كانت
      // البايتات التالفة بتوصل للطرف التاني كفقاعة مكسورة، والمستخدم بيدوس
      // «إعادة» على الفاضي لأن نفس الملف هيفشل كل مرة.
      if (payload.isImage && !await imageDecodes(payload)) {
        // فشل دائم: نفس الملف هيفشل كل مرة، فالرسالة بتوصل للمستخدم على
        // طول من غير زرار «إعادة» ولا طابور — `chat_screen` بيعامل
        // [MediaUploadRejected] كفشل دائم وبيعرض رسالته زي ما هي.
        throw const MediaUploadRejected(
          'الصورة دي مش بتتفتح — يمكن تكون تالفة. جرّب صورة تانية.',
        );
      }
      final int payloadLimit =
          limitFor(mime: payload.mime, isVideo: payload.isVideo);
      if (payload.size > payloadLimit) {
        throw MediaTooLarge(payload.size, limit: payloadLimit);
      }
      onProgress?.call(0);
      // الرفع بيمشي على المزوّد الشغال (B2) — الشاشات كلها بتتكلم مع
      // MediaService، فالتحويل ما بيلمسش ولا شاشة.
      final path = await activeMediaStorage.upload(
        chatId: chatId,
        uid: uid,
        media: payload,
        onProgress: onProgress,
        cancel: cancel,
      );
      // الملف موجود على الجهاز أصلًا: بنحفظه في الكاش تحت المسار على طول،
      // فالفقاعة بتعرض صورتك من جهازك بدل ما تنزّلها من السيرفر تاني —
      // ولو القراءة من السيرفر فشلت، صورتك بتبان برضه.
      final local = payload.localFile;
      if (local != null) {
        if (strippedTemp != null) {
          // ملف مؤقت بيتحذف تحت: بنستنى النسخ للكاش قبل الحذف.
          await MediaCache.instance.put(path, local);
        } else {
          unawaited(MediaCache.instance.put(path, local));
        }
      }
      return path;
    } finally {
      // النسخة المنزوعة مؤقتة: بنمسحها بعد الرفع على طول.
      if (strippedTemp != null) {
        try {
          if (await strippedTemp.exists()) await strippedTemp.delete();
        } catch (_) {
          // الكاش بيتنضف لوحده
        }
      }
    }
  }

  /// حذف مصغّرة رُفعت لكن الرسالة الأصلية فشلت قبل ما تشير لها.
  Future<void> deleteUploaded(String path) => activeMediaStorage.delete(path);

  /// نسخة من الصورة من غير ميتاداتا — أو null لو مفيش حاجة تتشال.
  ///
  /// PDF والفيديو وأي مستند مش صورة بيعدّوا زي ما هم: [supports] بيتأكد
  /// من النوع قبل أي حاجة، والتجريد بيحافظ على النوع الأصلي (مفيش تحويل
  /// صيغة، فالـAVATAR_MIME والـSTATUS_MIME على السيرفر ما بيتغيروش).
  Future<PickedMedia?> _withoutMetadata(PickedMedia media) async {
    if (!media.isImage || !ImageMetadataStripper.supports(media.mime)) {
      return null;
    }
    final File? file = media.localFile;
    if (file != null) {
      CompressedImage? stripped;
      try {
        stripped = await ImageCompressor.stripMetadata(
          file: file,
          name: media.name,
          mime: media.mime,
          size: media.size,
        );
      } on MetadataStripFailed {
        // التجريد وقع — مش «مفيش ميتاداتا». إعادة الترميز بتطلع ملف جديد
        // من الصفر، فمفيش EXIF/GPS ينتقل معاه: بنستخدمها بدل ما نرفع
        // الأصل بموقع المستخدم.
        stripped = await _reencodeWithoutMetadata(file, media);
        if (stripped == null) throw _metadataStripBlocked;
      }
      final File? out = stripped?.file;
      if (stripped == null || out == null) return null;
      return PickedMedia(
        file: out,
        name: media.name,
        mime: media.mime,
        size: stripped.size,
        isImage: true,
        width: media.width,
        height: media.height,
        originalSize: media.originalSize ?? media.size,
      );
    }
    final Uint8List? bytes = media.bytes;
    if (bytes == null) return null;
    Uint8List? clean;
    try {
      clean = ImageMetadataStripper.strip(bytes);
    } catch (_) {
      // بايتات مش قابلة للتحليل: إعادة ترميز بدل رفع صورة بموقعها.
      final CompressedImage? re = await ImageCompressor.compressBytes(
        bytes: bytes,
        name: media.name,
        mime: media.mime,
      );
      clean = re?.bytes;
      if (clean == null) throw _metadataStripBlocked;
    }
    if (clean == null || clean.length >= bytes.length) return null;
    return PickedMedia.fromBytes(
      bytes: clean,
      name: media.name,
      mime: media.mime,
      isImage: true,
      width: media.width,
      height: media.height,
      originalSize: media.originalSize ?? bytes.length,
    );
  }

  /// إعادة ترميز الصورة عشان تطلع من غير ميتاداتا.
  ///
  /// الخطة البديلة لما [ImageCompressor.stripMetadata] يقع: الإنكودر
  /// بيكتب ملف جديد من الصفر، فمفيش EXIF ولا GPS ينتقل معاه.
  static Future<CompressedImage?> _reencodeWithoutMetadata(
    File file,
    PickedMedia media,
  ) async {
    try {
      return await ImageCompressor.compressFile(
        file: file,
        name: media.name,
        mime: media.mime,
        size: media.size,
        maxEdge: sendMaxEdge,
        quality: sendQuality,
      );
    } catch (_) {
      return null;
    }
  }

  /// فشل دائم: الصورة مش بتتجرد من موقعها، ومش بنرفعها بموقعها.
  static const MediaUploadRejected _metadataStripBlocked = MediaUploadRejected(
    'مش قادر أجهّز الصورة من غير بيانات موقعها — جرّب صورة تانية.',
  );

  /// لينك قراءة مؤقت لعرض الصورة أو فتح الملف.
  /// آخر سبب فشل من [signedUrl] — `null` = آخر نداء نجح.
  ///
  /// `signedUrl` بترجّع `String?`، والـ`null` لوحده بيمسح المعلومة اللي
  /// التصنيف كله متبني عليها: 401 `not_signed_in` لازم يتعرف «الجلسة
  /// خلصت»، مش «ملف بايخ». السبب بيتسجل هنا عشان اللي فوق يقراه.
  String? lastSignedUrlFailure;

  /// خطّاف واحد لكل الشاشات: السيرفر قال إن الجلسة مش موجودة.
  ///
  /// بدل ما كل شاشة (الميديا، الفيديو، العارض، الأفاتار) تعالج
  /// `not_signed_in` لوحدها — ومعظمها ما كانش بيعالجها — التسجيل هنا
  /// بيغطيهم كلهم من نقطة واحدة.
  static void Function()? onSessionExpired;

  void _noteSessionExpired(Object error) {
    final String text = '$error'.toLowerCase();
    if (!text.contains('not_signed_in') && !text.contains('session_expired')) {
      return;
    }
    final void Function()? hook = onSessionExpired;
    if (hook == null) return;
    try {
      hook();
    } catch (_) {
      // الخطّاف نفسه مايفشلش العملية اللي جواه
    }
  }

  Future<String?> signedUrl(String path, {String? bucketId}) async {
    try {
      if (bucketId != null && bucketId != bucket) {
        return await Supabase.instance.client.storage
            .from(bucketId)
            .createSignedUrl(path, 900);
      }
      final media = await activeMediaStorage.readUrl(path);
      lastSignedUrlFailure = media == null ? 'signed_url_unavailable' : null;
      if (media == null) {
        // null من غير سبب = مش قادرين نعرف هو سباق جلسة ولا فشل RPC ولا
        // مسار مش موجود. السطر ده هو اللي بيخلي السبب يتقال في اللوج.
        debugPrint('[media] signedUrl null (no reason) for $path');
      }
      return media?.url;
    } catch (error) {
      // الـnull الصامت كان بيخلّي «صورة مكسورة» تظهر من غير أي أثر يقول
      // ليه. السبب بيتطبع هنا (المسار + نوع الخطأ) وبيرجع null زي الأول
      // عشان المسارات اللي فوق تفضل شغالة.
      lastSignedUrlFailure = 'read_url_failed: $error';
      _noteSessionExpired(error);
      debugPrint('[media] signedUrl failed for $path → $error');
      return null;
    }
  }

  /// أخطاء الرفع اللي مش هتتحل بإعادة المحاولة: الملف كبير، أو مساحة
  /// التخزين خلصت. الاتنين فشل دائم — إعادة المحاولة بتاكل بطارية وداتا
  /// على الفاضي، والمستخدم محتاج رسالة مفهومة بدل «مفيش نت».
  static bool isPermanentUploadError(Object error) =>
      isTooLargeError(error) ||
      error is MediaStorageFull ||
      error is MediaUploadRejected;

  /// هل الفشل الدائم سببه الملف نفسه (حجم أو نوع)؟
  ///
  /// الفرق مهم وقت المسح: الملف اللي سببه حجمه أو نوعه مش هينفع أبدًا،
  /// فمسح النسخة المحلية مش بيضيّع حاجة. أما امتلاء التخزين أو رفض
  /// مؤقت فمش سبب لمسح النسخة الوحيدة اللي المستخدم عنده — بعد ما
  /// المساحة تتفضّى نفس الملف هينفع يترفع.
  static bool isFileFatalError(Object error) =>
      isTooLargeError(error) || error is MediaUploadRejected;

  /// الرسالة العربية اللي تتعرض للمستخدم لخطأ رفع دائم.
  ///
  /// الرقم اللي بيتطبع هو **الحد اللي اتطبّق فعلًا**، مش رقم ثابت. قبل كده
  /// كان بيرجع لـ`maxUploadBytes` (١٠ ميجا) لما الخطأ مالوش حد — فملف
  /// ١.٢ كيلوبايت كان بيتقال له «أكبر من ١٠ ميجا». لو الحد نفسه مش معروف،
  /// الرسالة بتقول كده من غير رقم بدل ما تخترع واحد.
  static String permanentUploadMessage(Object error) {
    if (error is MediaUploadRejected) return error.message;
    if (error is MediaStorageFull) return MediaStorageFull.message;
    // **الرسالة بتتبع نوع الخطأ، مش العكس.** قبل كده أي خطأ دائم كان
    // بيتقال له «أكبر من … ميجا» — فملف مرفوض لأن نوعه مش مسموح كان
    // بيتقال له إن حجمه كبير. لو الخطأ مش خطأ حجم، مفيش رقم يتقال.
    if (error is! MediaTooLarge && !isTooLargeError(error)) {
      return 'مش قادر أبعت الملف ده — جرّب ملف تاني';
    }
    // خطأ حجم من غير حد صريح بياخد أوسع سقف معروف (`maxUploadBytes`)، مش
    // رقم مخترع: ده الحد اللي اطبق فعلًا على أي نوع مش متخصص. الرقم بيتشال
    // بس لو السقف نفسه مش معروف (<= 0) — الحالة اللي الرسالة القديمة كانت
    // بتخترع فيها رقم.
    final int limit = error is MediaTooLarge
        ? (error.limit ?? maxUploadBytes)
        : maxUploadBytes;
    if (limit <= 0) {
      return 'الملف أكبر من الحد المسموح — مش هينفع يتبعت';
    }
    return 'الملف أكبر من ${_sizeLabelOf(limit)} — مش هينفع يتبعت';
  }

  /// حجم مقروء: ميجا للكبير، كيلو للصغير. الرقم لازم يوصف الحد الحقيقي،
  /// فحد ٥٠٠ كيلو ما يتكتبش «٠ ميجا».
  static String _sizeLabelOf(int bytes) {
    if (bytes >= 1024 * 1024) {
      final double mb = bytes / (1024 * 1024);
      final String n = mb == mb.roundToDouble()
          ? Ar.number(mb.round())
          : Ar.number(mb.roundToDouble());
      return '$n ميجا';
    }
    return '${Ar.number((bytes / 1024).ceil())} كيلو';
  }
}
