import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// مرفق جاهز للرفع: الملف على الجهاز + بياناته.
class PickedMedia {
  const PickedMedia({
    required this.file,
    required this.name,
    required this.mime,
    required this.size,
    this.isImage = false,
    this.width,
    this.height,
  });

  final File file;
  final String name;
  final String mime;
  final int size;
  final bool isImage;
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

  final ImagePicker _picker = ImagePicker();

  Future<PickedMedia?> pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return null;

    final original = File(picked.path);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final target = '${original.parent.path}/cmp_$stamp.jpg';

    File upload = original;
    try {
      // 1280px أقصى عرض/طول و75% جودة — الـ egress في الخطة المجانية
      // هو أول حاجة هتتعب، فبنقلل الحجم قبل الرفع.
      final compressed = await FlutterImageCompress.compressAndGetFile(
        original.path,
        target,
        minWidth: 1280,
        minHeight: 1280,
        quality: 75,
        format: CompressFormat.jpeg,
      );
      if (compressed != null) {
        upload = File(compressed.path);
      }
    } catch (_) {
      // لو الضغط فشل بنرفع الأصل — أحسن من إننا نمنع الإرسال
    }

    final size = await upload.length();
    return PickedMedia(
      file: upload,
      name: 'صورة_$stamp.jpg',
      mime: 'image/jpeg',
      size: size,
      isImage: true,
    );
  }

  Future<PickedMedia?> pickFile() async {
    final result = await FilePicker.platform.pickFiles(withData: false);
    final files = result?.files;
    if (files == null || files.isEmpty) return null;
    final picked = files.first;
    final path = picked.path;
    if (path == null) return null;

    final file = File(path);
    final size = await file.length();
    return PickedMedia(
      file: file,
      name: picked.name,
      mime: _mimeOf(picked.name),
      size: size,
    );
  }

  String _mimeOf(String name) {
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
      case 'zip':
        return 'application/zip';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'xls':
        return 'application/vnd.ms-excel';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'mp3':
        return 'audio/mpeg';
      case 'mp4':
        return 'video/mp4';
      default:
        return 'application/octet-stream';
    }
  }

  /// بيرفع الملف ويرجع المسار جوه الباكت.
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
  }) async {
    final safeName = media.name.replaceAll(RegExp(r'[^\w\.\-]+'), '_');
    final path = '$chatId/$uid/${DateTime.now().millisecondsSinceEpoch}_$safeName';

    await Supabase.instance.client.storage.from(bucket).upload(
          path,
          media.file,
          fileOptions: FileOptions(contentType: media.mime, upsert: false),
        );
    return path;
  }

  /// لينك موقّع مؤقت لعرض الصورة أو فتح الملف (ساعة).
  Future<String?> signedUrl(String path) async {
    try {
      return await Supabase.instance.client.storage
          .from(bucket)
          .createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }
}
