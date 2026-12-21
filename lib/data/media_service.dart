import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../design/app_design.dart';
import 'media_storage.dart';
import 'permission_service.dart';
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

/// الملف أكبر من حد الباكت.
///
/// الباكت `chat-media` مسجّل عليه `file_size_limit = 10485760` في
/// patch_022، وأي حاجة أكبر بترجع 413 بعد ما البايتات تتحوّل على الشبكة
/// كلها. الفحص هنا بيحصل قبل أول بايت، والرسالة بتوصل للمستخدم مفهومة.
class MediaTooLarge implements Exception {
  const MediaTooLarge(this.size);

  final int size;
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
    this.width,
    this.height,
  })  : localFile = file,
        bytes = null;

  PickedMedia.fromBytes({
    required Uint8List bytes,
    required this.name,
    required this.mime,
    this.isImage = false,
    this.isVideo = false,
    this.width,
    this.height,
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

  /// فيديو: الحد بتاعه أكبر (٥٠ ميجا) وليه صورة مصغرة ومشغل.
  final bool isVideo;
  final int? width;
  final int? height;

  Map<String, dynamic> toMetadata(String path) => <String, dynamic>{
        'path': path,
        'name': name,
        'size': size,
        'mime': mime,
        if (width != null) 'width': width,
        if (height != null) 'height': height,
      };
}

/// اختيار الصور والملفات، الضغط، الرفع، واللينكات الموقعة.
///
/// مسار الرفع إجباري: <chat_id>/<user_id>/<file> — ده اللي صلاحيات
/// التخزين في الداتابيز بتتحقق منه (أول مجلد = المحادثة، تاني = المستخدم).
class MediaService {
  MediaService._();

  static final MediaService instance = MediaService._();

  static const String bucket = 'chat-media';

  /// الحد الموحّد للمرفق الواحد: ١٥٠ ميجا (قرار صاحب المشروع 2026-12-21).
  ///
  /// نفس الرقم في media-upload-url وmedia-verify وmedia-cleanup — لو اتغيّر
  /// في واحد منهم لازم يتغيّر في الباقي، وإلا السيرفر بيرفض بعد ما البايتات
  /// تكون اتحوّلت كلها.
  static const int maxUploadBytes = 150 * 1024 * 1024;

  /// حد الفيديو: ١٥٠ ميجا زي الباقي (بقى نفس حد الصور والملفات).
  ///
  /// سايبين الاسم منفصل عشان لو رجعنا نفرّق بينهم تاني، المكان واحد.
  static const int maxVideoBytes = VideoMedia.maxBytes;

  /// الحد المناسب لنوع الملف.
  static int limitFor({String? mime, bool isVideo = false}) =>
      (isVideo || VideoMedia.isVideoMime(mime))
          ? maxVideoBytes
          : maxUploadBytes;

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

  Future<PickedMedia?> pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return null;
    if (kIsWeb) {
      final mime = _mimeOf(picked.name);
      if (mime == null || !mime.startsWith('image/')) {
        throw UnsupportedMediaType(picked.name);
      }
      final size = await picked.length();
      if (size > maxUploadBytes) throw MediaTooLarge(size);
      return PickedMedia.fromBytes(
        bytes: await picked.readAsBytes(),
        name: picked.name,
        mime: mime,
        isImage: true,
      );
    }

    final original = File(picked.path);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final target = '${original.parent.path}/cmp_$stamp.webp';

    File upload = original;
    var name = 'صورة_$stamp.webp';
    var mime = 'image/webp';

    try {
      // 1080px و65% بصيغة WebP — الـ egress في الخطة المجانية أول حاجة
      // هتتعب، وWebP بيدي نفس الوضوح بتلت الحجم تقريبًا.
      //
      // قبل ما نغيّر الصيغة، قارنّا سكرين شوت عربي (نص 40px على خلفية
      // سودا) بين JPEG 1280/75 وWebP 1080/65: النص في WebP مش أقل
      // وضوح، والحجم 23 ك.ب مقابل 72 ك.ب.
      final compressed = await FlutterImageCompress.compressAndGetFile(
        original.path,
        target,
        minWidth: activeDesign.value.images.messageImageWidth,
        minHeight: activeDesign.value.images.messageImageWidth,
        quality: activeDesign.value.images.compressionQuality,
        format: CompressFormat.webp,
      );
      if (compressed != null) {
        upload = File(compressed.path);
      } else {
        // لو WebP مش متاح على الجهاز، بنرجع لـ JPEG بنفس المقاس
        final fallback = await FlutterImageCompress.compressAndGetFile(
          original.path,
          '${original.parent.path}/cmp_$stamp.jpg',
          minWidth: 1080,
          minHeight: 1080,
          quality: 70,
          format: CompressFormat.jpeg,
        );
        if (fallback != null) {
          upload = File(fallback.path);
          name = 'صورة_$stamp.jpg';
          mime = 'image/jpeg';
        }
      }
    } catch (_) {
      // لو الضغط فشل بنرفع الأصل — أحسن من إننا نمنع الإرسال.
      // ساعتها لازم الاسم والنوع يوصفوا الملف الحقيقي.
      final lower = original.path.toLowerCase();
      if (lower.endsWith('.png')) {
        name = 'صورة_$stamp.png';
        mime = 'image/png';
      } else if (lower.endsWith('.webp')) {
        name = 'صورة_$stamp.webp';
        mime = 'image/webp';
      } else {
        name = 'صورة_$stamp.jpg';
        mime = 'image/jpeg';
      }
    }

    final size = await upload.length();
    return PickedMedia(
      file: upload,
      name: name,
      mime: mime,
      size: size,
      isImage: true,
    );
  }

  /// الامتدادات المسموحة — نفس قائمة الباكت في patch_022 بالظبط.
  /// لو أضفت نوع هناك، زوده هنا، وإلا الرفع هيفشل بـ 415.
  static const List<String> allowedExtensions = <String>[
    'jpg',
    'jpeg',
    'png',
    'webp',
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
  ];

  Future<PickedMedia?> pickFile() async {
    // بنفلتر من الواجهة نفسها كمان، مش بس في الرفع.
    final result = await FilePicker.platform.pickFiles(
      withData: false,
      withReadStream: kIsWeb,
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
    );
    final files = result?.files;
    if (files == null || files.isEmpty) return null;
    final picked = files.first;
    if (kIsWeb) {
      final mime = _mimeOf(picked.name);
      if (mime == null) throw UnsupportedMediaType(picked.name);
      final isVideo = VideoMedia.mimeFor(picked.name) != null;
      final maxBytes = limitFor(mime: mime, isVideo: isVideo);
      if (picked.size > maxBytes) throw MediaTooLarge(picked.size);
      final stream = picked.readStream;
      if (stream == null) return null;
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in stream) {
        if (bytes.length + chunk.length > maxBytes) {
          throw MediaTooLarge(bytes.length + chunk.length);
        }
        bytes.add(chunk);
      }
      return PickedMedia.fromBytes(
        bytes: bytes.takeBytes(),
        name: picked.name,
        mime: mime,
        isImage: mime.startsWith('image/'),
        isVideo: isVideo,
      );
    }
    final path = picked.path;
    if (path == null) return null;

    final mime = _mimeOf(picked.name);
    if (mime == null) throw UnsupportedMediaType(picked.name);

    final file = File(path);
    final size = await file.length();
    return PickedMedia(
      file: file,
      name: picked.name,
      mime: mime,
      size: size,
    );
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
        // gif / zip / xls / أي حاجة تانية: الباكت بيرفضها، فبنرفضها هنا
        // برسالة مفهومة بدل 415 من السيرفر.
        return null;
    }
  }

  /// اختيار فيديو من المعرض أو تصويره بالكاميرا.
  ///
  /// التصوير بيمشي على كاميرا النظام، فمفيش إذن كاميرا في التطبيق نفسه
  /// (ومفيش `CAMERA` في المانيفست) — نفس أسلوب الصور.
  Future<PickedMedia?> pickVideo({bool camera = false}) async {
    // الكاميرا معلنة في المانيفست (بتیجي من بلجن المكالمات)، فلازم الإذن
    // قبل فتح كاميرا النظام، وإلا الطلب بيرجع مرفوض من غير أي شرح.
    if (camera && !await PermissionService.instance.ensureCamera()) return null;
    final picked = await _picker.pickVideo(
      source: camera ? ImageSource.camera : ImageSource.gallery,
    );
    if (picked == null) return null;
    if (kIsWeb) {
      final mime = VideoMedia.mimeFor(picked.name);
      if (mime == null) throw UnsupportedMediaType(picked.name);
      final size = await picked.length();
      if (size > maxVideoBytes) throw MediaTooLarge(size);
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
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
  }) async {
    if (media.size > limitFor(mime: media.mime, isVideo: media.isVideo)) {
      throw MediaTooLarge(media.size);
    }
    // الرفع بيمشي على المزوّد الشغال (B2) — الشاشات كلها بتتكلم مع
    // MediaService، فالتحويل ما بيلمسش ولا شاشة.
    return activeMediaStorage.upload(
      chatId: chatId,
      uid: uid,
      media: media,
      onProgress: onProgress,
    );
  }

  /// لينك قراءة مؤقت لعرض الصورة أو فتح الملف.
  Future<String?> signedUrl(String path, {String? bucketId}) async {
    try {
      if (bucketId != null && bucketId != bucket) {
        return await Supabase.instance.client.storage
            .from(bucketId)
            .createSignedUrl(path, 900);
      }
      final media = await activeMediaStorage.readUrl(path);
      return media?.url;
    } catch (_) {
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

  /// الرسالة العربية اللي تتعرض للمستخدم لخطأ رفع دائم.
  static String permanentUploadMessage(Object error) {
    if (error is MediaUploadRejected) return error.message;
    if (error is MediaStorageFull) return MediaStorageFull.message;
    return 'الملف أكبر من ١٠ ميجا — مش هينفع يتبعت';
  }
}
