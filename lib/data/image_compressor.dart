import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'image_compress_stub.dart'
    if (dart.library.html) 'image_compress_web.dart' as web_codec;

/// صورة جاهزة للرفع: الملف/البايتات المضغوطة، وحجم الأصل للمقارنة.
class CompressedImage {
  const CompressedImage({
    this.file,
    this.bytes,
    required this.name,
    required this.mime,
    required this.size,
    required this.originalSize,
    this.width,
    this.height,
  });

  /// على الموبايل: ملف على القرص (الطابور بيحتاجه لما النت يقطع).
  final File? file;

  /// على الويب: بايتات في الذاكرة.
  final Uint8List? bytes;

  final String name;
  final String mime;
  final int size;
  final int originalSize;
  final int? width;
  final int? height;

  /// نسبة التوفير 0..1 (مش بنعرض رقم سالب لو الناتج أكبر).
  double get savedFraction {
    if (originalSize <= 0) return 0;
    final saved = (originalSize - size) / originalSize;
    return saved <= 0 ? 0 : (saved > 1 ? 1 : saved);
  }
}

/// ضغط الصور قبل الرفع — المكان الوحيد اللي بيعرف المقاسات والجودة.
///
/// ليه أصلاً؟ النت عند صاحب المشروع محدود، والتخزين حسابين مجانيين
/// (١٠ جيجا لكل واحد). صورة كاميرا ٤ ميجا بتتحول لـ~٢٥٠ ك.ب بنفس الشكل
/// على شاشة الموبايل، يعني ٩٤٪ توفير في النت والمساحة والتنزيل عند الطرف
/// التاني.
///
/// القواعد اللي الكود ده بيحترمها:
/// * **مفيش تكبير:** صورة أصغر من الحد بتفضل بمقاسها — التكبير بيزيد
///   الحجم وبيوحّش الصورة.
/// * **مفيش ضغط لحاجة صغيرة:** تحت [smallFloor] الضغط مش مستاهل وقت
///   وبطارية من غير توفير محسوس.
/// * **الأصل بيكسب لو الناتج أكبر:** بعض الصور (سكرين شوت WebP أصلًا، أو
///   صورة بألوان قليلة) بتكبر لما تتحول لـWebP — بنقارن ونرجّع الأصغر.
/// * **مفيش تعليق:** كل عملية ليها مهلة ([timeout])، ولو عدّتها أو فشلت
///   الإرسال بيكمل بالأصل.
class ImageCompressor {
  ImageCompressor._();

  /// أقصى ضلع بعد الضغط. ١٤٤٠ كفاية لشاشة موبايل ٣x وللتكبير شوية،
  /// وبيوفر أكتر من ٢٠٪ عن ١٩٢٠ بدون فرق ملحوظ في الشات.
  static const int maxEdge = 1440;

  /// جودة WebP. ٧٠ هي اللي بنقيس عليها: نص الحجم تقريبًا مقارنة بـ٩٠
  /// بدون فرق تشوفه العين على شاشة موبايل.
  static const int quality = 70;

  /// أقل من كده مفيش فايدة من إعادة الترميز.
  static const int smallFloor = 160 * 1024;

  /// أقصى وقت لعملية ضغط واحدة.
  static const Duration timeout = Duration(seconds: 20); // design-lint: ok — مؤقت/مهلة، مش حركة
 // design-lint: ok — مهلة الضغط، مش مدة حركة
  /// هل الملف ده يستاهل الضغط أصلاً؟
  static bool worthCompressing(int bytes, {String? mime}) {
    if (bytes <= 0) return false;
    if (bytes <= smallFloor) return false;
    if (mime != null && !mime.startsWith('image/')) return false;
    // GIF متحرك: تحويله لصورة ثابتة بيضيّع الأنيميشن، فبنسيبه.
    if (mime == 'image/gif') return false;
    return true;
  }

  /// الناتج مش أصغر بفايدة؟ نرجّع الأصل.
  static bool keepOriginal({required int original, required int compressed}) {
    if (compressed <= 0) return true;
    // أقل من ٥٪ توفير مش مستاهل تغيير الصيغة.
    return compressed >= (original * 0.95).round();
  }

  /// المقاس الهدف: تصغير بس، ومفيش تكبير.
  static ({int width, int height}) targetSize(
    int width,
    int height, {
    int maxEdge = maxEdge,
  }) {
    final longest = width > height ? width : height;
    if (longest <= 0) return (width: width, height: height);
    if (longest <= maxEdge) return (width: width, height: height);
    final scale = maxEdge / longest;
    final w = (width * scale).round();
    final h = (height * scale).round();
    return (width: w < 1 ? 1 : w, height: h < 1 ? 1 : h);
  }

  /// اسم الملف بعد الضغط: نفس الاسم بامتداد webp.
  static String nameFor(String originalName, String mime) {
    final ext = mime == 'image/webp' ? 'webp' : (mime == 'image/jpeg' ? 'jpg' : 'webp');
    final dot = originalName.lastIndexOf('.');
    final base = dot > 0 ? originalName.substring(0, dot) : originalName;
    return '$base.$ext';
  }

  /// ضغط صورة من ملف (الموبايل). بيرجع null لو مش قادر أو مش مستاهل.
  static Future<CompressedImage?> compressFile({
    required File file,
    required String name,
    required String mime,
    required int size,
    int maxEdge = maxEdge,
    int quality = quality,
    Duration timeout = timeout,
  }) async {
    if (!worthCompressing(size, mime: mime)) return null;
    try {
      return await _compressFile(
        file: file,
        name: name,
        mime: mime,
        size: size,
        maxEdge: maxEdge,
        quality: quality,
      ).timeout(timeout);
    } catch (_) {
      // مهلة أو فشل إنكودر: الإرسال بيكمل بالأصل.
      return null;
    }
  }

  static Future<CompressedImage?> _compressFile({
    required File file,
    required String name,
    required String mime,
    required int size,
    required int maxEdge,
    required int quality,
  }) async {
    final dims = await _dimensionsOf(file);
    if (dims == null) return null;
    final target = targetSize(dims.width, dims.height, maxEdge: maxEdge);

    // اسم فريد: الطابع الزمني بالمللي ثانية كان بيتكرر لصورتين في نفس
    // اللحظة، والتانية كانت بتكتب فوق الأولى. والمكان مجلد النظام المؤقت
    // مش جنب الملف الأصلي.
    final outPath = _tempPath('cmp', 'webp');
    final compressed = await FlutterImageCompress.compressAndGetFile(
      file.path,
      outPath,
      // minWidth/minHeight هنا هما المقاس الهدف بالظبط (الإنكودر بياخد
      // أكبر نسبة بينهم)، فمفيش تكبير للصور الصغيرة.
      minWidth: target.width,
      minHeight: target.height,
      quality: quality,
      format: CompressFormat.webp,
      // دوران EXIF: صور الكاميرا بتيجي واخدة اتجاه في الميتاداتا، ومن
      // غير التصحيح بتطلع نايمة على جنبها.
      autoCorrectionAngle: true,
    );
    if (compressed == null) return null;
    final out = File(compressed.path);
    final outSize = await out.length();
    if (outSize <= 0) {
      await _delete(out);
      return null;
    }
    if (keepOriginal(original: size, compressed: outSize)) {
      await _delete(out);
      return null;
    }
    return CompressedImage(
      file: out,
      name: nameFor(name, 'image/webp'),
      mime: 'image/webp',
      size: outSize,
      originalSize: size,
      width: target.width,
      height: target.height,
    );
  }

  /// أقصى ضلع في التحويل لـJPEG.
  ///
  /// التحويل مش ضغط: بنسيب الصورة بمقاسها إلا لو أطول ضلع عدّى ٤٠٩٦
  /// (بانوراما مثلًا). البلجن بيصغّر بس ومبيكبّرش.
  static const int transcodeMaxEdge = 4096;

  /// تحويل صورة بصيغة مش من قايمة الإرسال (HEIC/HEIF/AVIF/BMP/TIFF) لـJPEG.
  ///
  /// ليه؟ فلاتر (ومعظم المستقبلين) مش بيفكّوا ترميز HEIC، فالصورة بتوصل
  /// مكسورة. الإنكودر الأصلي بيفكّها على أندرويد ٩+، والناتج JPEG عادي.
  /// بيرجع null لو مش قادر — ساعتها الشات بيقول للمستخدم النوع مش مدعوم
  /// بدل ما يبعت صورة مش هتتفتح.
  static Future<CompressedImage?> toJpeg({
    required File file,
    required String name,
    int quality = 88,
    Duration timeout = timeout,
  }) async {
    try {
      return await _toJpeg(
        file: file,
        name: name,
        quality: quality,
      ).timeout(timeout);
    } catch (_) {
      // مهلة أو فشل إنكودر
      return null;
    }
  }

  static Future<CompressedImage?> _toJpeg({
    required File file,
    required String name,
    required int quality,
  }) async {
    final originalSize = await file.length();
    final outPath = _tempPath('conv', 'jpg');
    final converted = await FlutterImageCompress.compressAndGetFile(
      file.path,
      outPath,
      minWidth: transcodeMaxEdge,
      minHeight: transcodeMaxEdge,
      quality: quality,
      format: CompressFormat.jpeg,
      // صور الكاميرا بتيجي واخدة اتجاهها في EXIF، ومن غير التصحيح بتطلع
      // نايمة على جنبها.
      autoCorrectionAngle: true,
    );
    if (converted == null) return null;
    final out = File(converted.path);
    final outSize = await out.length();
    if (outSize <= 0) {
      await _delete(out);
      return null;
    }
    return CompressedImage(
      file: out,
      name: nameFor(name, 'image/jpeg'),
      mime: 'image/jpeg',
      size: outSize,
      originalSize: originalSize,
    );
  }

  /// ضغط صورة من بايتات (الويب، وأي مكان مفيش ملف).
  static Future<CompressedImage?> compressBytes({
    required Uint8List bytes,
    required String name,
    required String mime,
    int maxEdge = maxEdge,
    double quality = quality / 100,
    Duration timeout = timeout,
  }) async {
    if (!worthCompressing(bytes.length, mime: mime)) return null;
    if (!kIsWeb) return null;
    final encoded = await web_codec.encodeImageBytes(
      bytes,
      mime: mime,
      maxEdge: maxEdge,
      quality: quality,
      timeout: timeout,
    );
    if (encoded == null) return null;
    if (keepOriginal(original: bytes.length, compressed: encoded.bytes.length)) {
      return null;
    }
    return CompressedImage(
      bytes: encoded.bytes,
      name: nameFor(name, encoded.mime),
      mime: encoded.mime,
      size: encoded.bytes.length,
      originalSize: bytes.length,
      width: encoded.width,
      height: encoded.height,
    );
  }

  /// مسار فريد في مجلد النظام المؤقت.
  static int _tempSeq = 0;

  static String _tempPath(String prefix, String ext) {
    // العدّاد مش الطابع الزمني: نداءين في نفس الميكروثانية كانوا بياخدوا
    // نفس المسار.
    final int stamp = DateTime.now().microsecondsSinceEpoch;
    return '${Directory.systemTemp.path}/${prefix}_${stamp}_${_tempSeq++}.$ext';
  }

  /// مقاس الصورة من غير فكّها كاملة في الذاكرة.
  ///
  /// اتجاه EXIF بيتقرا هنا: صور الكاميرا بتتخزن أفقية وبتحمل اتجاهها في
  /// الميتاداتا، فالمقاس الخام بيطلع عرض/ارتفاع متبادلين. القراءة بـDart
  /// خالص (APP1 → وسم 0x0112) من غير أي مكتبة.
  static Future<({int width, int height})?> _dimensionsOf(File file) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      if (descriptor.width <= 0 || descriptor.height <= 0) return null;
      final int? orientation = await _exifOrientation(file);
      // 5–8 معناها الصورة مدوّرة ٩٠° أو ٢٧٠°: العرض والارتفاع متبادلين.
      if (orientation != null && orientation >= 5 && orientation <= 8) {
        return (width: descriptor.height, height: descriptor.width);
      }
      return (width: descriptor.width, height: descriptor.height);
    } catch (_) {
      return null;
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  /// اتجاه EXIF (1–8) من أول APP1 في JPEG، أو null لو مش JPEG/مفيش وسم.
  static Future<int?> _exifOrientation(File file) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open();
      final Uint8List head = await raf.read(2);
      if (head.length < 2 || head[0] != 0xFF || head[1] != 0xD8) return null;
      var offset = 2;
      while (offset < 131072) {
        await raf.setPosition(offset);
        final Uint8List marker = await raf.read(4);
        if (marker.length < 4 || marker[0] != 0xFF) return null;
        if (marker[1] == 0xDA) return null; // بداية بيانات الصورة
        final int length = (marker[2] << 8) | marker[3];
        if (length < 2) return null;
        if (marker[1] == 0xE1) {
          final int? orientation =
              _orientationFromExif(await raf.read(length - 2));
          if (orientation != null) return orientation;
        }
        offset += 2 + length;
      }
    } catch (_) {
      return null;
    } finally {
      try {
        await raf?.close();
      } catch (_) {
        // مقفول خلاص
      }
    }
    return null;
  }

  /// وسم 0x0112 من بلوك APP1.
  static int? _orientationFromExif(Uint8List payload) {
    if (payload.length < 16) return null;
    const List<int> exifHeader = <int>[0x45, 0x78, 0x69, 0x66, 0, 0];
    for (var i = 0; i < exifHeader.length; i++) {
      if (payload[i] != exifHeader[i]) return null;
    }
    const int tiff = 6;
    if (payload.length < tiff + 8) return null;
    final bool little = payload[tiff] == 0x49 && payload[tiff + 1] == 0x49;
    int u16(int at) => little
        ? payload[at] | (payload[at + 1] << 8)
        : (payload[at] << 8) | payload[at + 1];
    int u32(int at) => little
        ? payload[at] |
            (payload[at + 1] << 8) |
            (payload[at + 2] << 16) |
            (payload[at + 3] << 24)
        : (payload[at] << 24) |
            (payload[at + 1] << 16) |
            (payload[at + 2] << 8) |
            payload[at + 3];
    final int ifd = tiff + u32(tiff + 4);
    if (ifd < 0 || ifd + 2 > payload.length) return null;
    final int count = u16(ifd);
    for (var i = 0; i < count; i++) {
      final int entry = ifd + 2 + i * 12;
      if (entry + 12 > payload.length) return null;
      if (u16(entry) == 0x0112) {
        final int value = u16(entry + 8);
        return value >= 1 && value <= 8 ? value : null;
      }
    }
    return null;
  }

  static Future<void> _delete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // الكاش بيتنضف لوحده
    }
  }
}
