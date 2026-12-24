import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'image_compress_stub.dart'
    if (dart.library.js_interop) 'image_compress_web.dart' as web_codec;
import 'image_compressor.dart';

/// مصغّرة صغيرة للصورة، بتترفع مع الصورة وبمسارها في ميتاداتا الرسالة.
///
/// ليه؟ قاعدة المستخدم: مفيش ملف كامل بيتنزّل غير بالدوس، والمصغّرة (بضعة
/// كيلوبايت) هي الاستثناء الوحيد عشان المعرض والقايمة يبانوا صور مش مربعات
/// رمادية. الفيديو عنده مصغّرة من زمان؛ الصورة كانت بتفتح الأصل كله.
///
/// القواعد:
/// * أطول ضلع [maxEdge] — أكبر من كده مفيش فايدة في بلاطة شبكة.
/// * WebP بجودة [quality] — نفس صيغة ضغط الصور في التطبيق.
/// * **مش شرط:** أي فشل بيرجّع null، والإرسال بيكمل من غيره.
/// * الأصل ما بيتغيّرش ولا بيتنزّل: المصغّرة ملف تاني خالص.
class ImageThumbnail {
  ImageThumbnail._();

  /// أطول ضلع في المصغّرة. بلاطة المعرض ~١٢٠dp، و٢٠٠ بتغطي شاشة ٣x.
  static const int maxEdge = 200;

  /// جودة WebP للمصغّرة: ٦٠ كفاية لصورة ٢٠٠px، والناتج عادة < ٢٠ ك.ب.
  static const int quality = 60;

  /// سقف وقت التوليد: الصورة مش مستاهلة تعطّل الإرسال.
  static const Duration timeout = Duration(seconds: 8); // design-lint: ok (مهلة ترميز، مش حركة)

  /// خطّاف للاختبارات: إنكودر النظام مش متاح في `flutter test`، فالاختبار
  /// بيحقن إنكودر بديل ويتحقق من باقي المسار (الرفع والميتاداتا).
  @visibleForTesting
  static Future<CompressedImage?> Function({
    File? file,
    Uint8List? bytes,
    required String name,
    required String mime,
  })? debugEncoder;

  /// اسم ملف المصغّرة من اسم الأصل: `photo.jpg` → `photo_thumb.webp`.
  static String nameFor(String originalName) {
    final int dot = originalName.lastIndexOf('.');
    final String base = dot > 0 ? originalName.substring(0, dot) : originalName;
    return '${base.isEmpty ? 'صورة' : base}_thumb.webp';
  }

  /// بتولّد المصغّرة من ملف (الموبايل) أو بايتات (الويب).
  ///
  /// بترجّع null لو مش قادرة — والنداء اللي بعدها بيكمّل من غير مصغّرة.
  static Future<CompressedImage?> generate({
    File? file,
    Uint8List? bytes,
    required String name,
    String mime = 'image/jpeg',
    int originalSize = 0,
  }) async {
    final hook = debugEncoder;
    if (hook != null) {
      return hook(file: file, bytes: bytes, name: name, mime: mime);
    }
    try {
      if (kIsWeb) {
        final Uint8List? data = bytes;
        if (data == null || data.isEmpty) return null;
        final web_codec.WebEncodedImage? out =
            await web_codec.encodeImageBytes(
          data,
          mime: mime,
          maxEdge: maxEdge,
          quality: quality / 100,
          timeout: timeout,
        );
        if (out == null || out.bytes.isEmpty) return null;
        return CompressedImage(
          bytes: out.bytes,
          name: nameFor(name),
          mime: out.mime,
          size: out.bytes.length,
          originalSize: originalSize,
          width: out.width,
          height: out.height,
        );
      }
      final File? source = file;
      if (source == null || !await source.exists()) return null;
      final ({int width, int height})? dims = await dimensionsOf(source);
      if (dims == null) return null;
      // تصغير بس: صورة أصغر من [maxEdge] بتفضل بمقاسها.
      final ({int width, int height}) target =
          ImageCompressor.targetSize(dims.width, dims.height, maxEdge: maxEdge);
      final Directory dir = Directory.systemTemp;
      final String outPath =
          '${dir.path}/thumb_${DateTime.now().microsecondsSinceEpoch}.webp';
      final encoded = await FlutterImageCompress.compressAndGetFile(
        source.path,
        outPath,
        minWidth: target.width,
        minHeight: target.height,
        quality: quality,
        format: CompressFormat.webp,
        // صور الكاميرا بتبقى مدوّرة بـEXIF: من غير التصحيح المصغّرة تطلع
        // نايمة على جنبها في المعرض.
        autoCorrectionAngle: true,
      ).timeout(timeout);
      if (encoded == null) return null;
      final File out = File(encoded.path);
      final int size = await out.length();
      if (size <= 0) {
        await _delete(out);
        return null;
      }
      // المصغّرة مش أصغر من الأصل؟ مفيش فايدة منها، والأصل هو اللي بيتعرض.
      if (originalSize > 0 && size >= originalSize) {
        await _delete(out);
        return null;
      }
      return CompressedImage(
        file: out,
        name: nameFor(name),
        mime: 'image/webp',
        size: size,
        originalSize: originalSize,
        width: target.width,
        height: target.height,
      );
    } catch (_) {
      // مهلة أو إنكودر مش موجود: المصغّرة تحسين مش شرط.
      return null;
    }
  }

  /// مقاس الصورة بالبكسل من الهيدر، من غير فك ترميز كامل.
  ///
  /// مستخدمة هنا (المصغّرة) وفي قرار «الصورة صغيرة، متلمسهاش» قبل الإرسال.
  static Future<({int width, int height})?> dimensionsOf(File file) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      if (descriptor.width <= 0 || descriptor.height <= 0) return null;
      return (width: descriptor.width, height: descriptor.height);
    } catch (_) {
      return null;
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  static Future<void> _delete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // اتمسح خلاص
    }
  }
}
