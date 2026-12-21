import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// صورة/فيديو حالة جاهز للرفع — بايتات في الذاكرة.
///
/// مش بنستخدم `PickedMedia` بتاع الميديا لأنه مبني على `File` من dart:io،
/// وده مش موجود على الويب. البايتات شغالة في كل المنصات.
class StatusMediaBytes {
  const StatusMediaBytes({
    required this.bytes,
    required this.name,
    required this.mime,
    this.isVideo = false,
    this.previewPath,
  });

  final Uint8List bytes;
  final String name;
  final String mime;
  final bool isVideo;

  /// مكان الملف الأصلي اللي المنتقي رجّعه: مسار مؤقت على الموبايل، وblob
  /// URL على الويب. بنستخدمه في معاينة الفيديو قبل النشر (فريم حقيقي) وفي
  /// حساب مدة الفيديو — البايتات لوحدها مش كفاية من غير `dart:io`.
  final String? previewPath;

  int get size => bytes.length;
}

/// الملف المختار أكبر من حد الميديا: بيترفض قبل ما يتقرا في الذاكرة.
class StatusMediaTooLarge implements Exception {
  const StatusMediaTooLarge();
}

/// نوع الملف اللي بنعلنه للسيرفر (`content_type` في media-upload-url والـPUT).
///
/// `XFile.mimeType` بيرجع null على أندرويد كتير، ووقتها الاعتماد على امتداد
/// الاسم أهم من نوع افتراضي ثابت: ملف webm لو اتعِلن mp4 بيتقبل كـsigning
/// بس القراءة بترجع نوع غلط. الامتداد هو الحقيقة، والنوع الافتراضي آخر حل.
String mediaMimeFor({
  required String name,
  String? declared,
  required bool video,
}) {
  final given = declared?.trim().toLowerCase();
  // النوع المعلن بيكسب، إلا لو بيناقض نوع الملف (mp4 معلن image/jpeg).
  if (given != null && given.isNotEmpty) {
    final contradicts =
        video ? given.startsWith('image/') : given.startsWith('video/');
    if (!contradicts) return given;
  }

  final dot = name.lastIndexOf('.');
  final ext = dot >= 0 && dot < name.length - 1
      ? name.substring(dot + 1).toLowerCase()
      : '';

  const videoMimes = <String, String>{
    'mp4': 'video/mp4',
    'm4v': 'video/mp4',
    'mov': 'video/quicktime',
    'webm': 'video/webm',
    'mkv': 'video/x-matroska',
    '3gp': 'video/3gpp',
  };
  const imageMimes = <String, String>{
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'heic': 'image/heic',
  };

  final table = video ? videoMimes : imageMimes;
  return table[ext] ?? (video ? 'video/mp4' : 'image/jpeg');
}

/// هل الملف فيديو؟ القرار من الملف نفسه (النوع المعلن أو الامتداد) مش من
/// الزرار اللي اتفتح بيه المنتقي: على الويب ممكن يختار mp4 من مسار الصور،
/// وساعتها كان بيتسجل صورة والعارض مايفتحش فيديو خالص.
bool isVideoFile(String name, {String? declared}) {
  const videoExts = <String>{
    'mp4',
    'm4v',
    'mov',
    'webm',
    'mkv',
    '3gp',
    'avi',
  };
  final dot = name.lastIndexOf('.');
  final ext = dot >= 0 && dot < name.length - 1
      ? name.substring(dot + 1).toLowerCase()
      : '';
  // الامتداد بيكسب على النوع المعلن: المنتقي على الويب بيرجّع mp4 ومعه
  // image/jpeg لو الملف اتختار من مسار الصور، والامتداد هو الحقيقة.
  if (videoExts.contains(ext)) return true;
  final mime = (declared ?? '').trim().toLowerCase();
  return mime.startsWith('video/');
}

/// فشل رفع الملف نفسه (مش فشل حفظ الصف). الشاشة بتعرض رسالة مختلفة عنه.
class StatusMediaUploadException implements Exception {
  StatusMediaUploadException(this.step, this.status);

  final String step;
  final int status;

  @override
  String toString() => 'StatusMediaUploadException($step, $status)';
}

/// ميديا الحالات على B2.
///
/// المسار `status/<uid>/<file>` هو هوية الملف — اللينك الموقّع بيموت بعد
/// 15 دقيقة، فمفيش أي لينك بيتخزن في صف أو كاش. القراءة بتمر على دالة
/// الحافة `media-read-url` اللي بتتحقق من صلاحية المشاهد، والرفع بيمر على
/// `media-upload-url` ثم PUT بدون توكن ثم `media-verify` (اللي بيتحقق من
/// الحجم ويمسح الأوبجكت لو أكبر من الحد).
class StatusMedia {
  StatusMedia({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  static const String folder = 'status';

  /// المسار: status/<uid>/<timestamp>_<name>.
  static String pathFor({required String uid, required String name}) {
    final safe = name.replaceAll(RegExp(r'[^\w\.\-]+'), '_');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    return '$folder/$uid/${stamp}_$safe';
  }

  /// بيرفع الملف ويرجّع المسار. أي فشل بيرمي استثناء برسالة مفهومة.
  Future<String> upload({
    required String uid,
    required StatusMediaBytes media,
  }) async {
    final path = pathFor(uid: uid, name: media.name);

    final signed = await _db.functions.invoke(
      'media-upload-url',
      body: <String, dynamic>{
        'path': path,
        'content_type': media.mime,
        'size': media.size,
      },
    );
    final data = signed.data;
    if (signed.status != 200 || data is! Map || data['url'] is! String) {
      throw StatusMediaUploadException('upload-url', signed.status);
    }

    // PUT على لينك B2 مباشرة — بدون توكن، اللينك نفسه هو التصريح.
    // package:http شغال على الويب والموبايل بنفس الكود.
    final response = await http.put(
      Uri.parse(data['url'] as String),
      headers: <String, String>{'Content-Type': media.mime},
      body: media.bytes,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StatusMediaUploadException('put', response.statusCode);
    }

    // التحقق من الحجم: 200 = مقبول، 413 = الأوبجكت اتشال.
    final verified = await _db.functions.invoke(
      'media-verify',
      body: <String, dynamic>{'path': path},
    );
    if (verified.status != 200) {
      throw StatusMediaUploadException('verify', verified.status);
    }
    return path;
  }

  /// كاش اللينكات في الذاكرة: اللينك صالح 15 دقيقة، فبنستخدمه 5 دقائق بس
  /// ونعيد التوقيع بعدها. من غيره كل فتح لعارض الحالة كان بيعمل رحلة شبكة
  /// كاملة (سبينر 10-15 ثانية) قبل ما الصورة تظهر.
  static final Map<String, ({String url, DateTime at})> _urlCache =
      <String, ({String url, DateTime at})>{};
  static const Duration _urlTtl = Duration(minutes: 5); // design-lint: ok (مؤقت أو مهلة، مش حركة)

  /// بيسخّن لينك حالة قبل ما تتعرض (العارض بينادي عليه للحالة الجاية).
  Future<void> warmUrl(String path) async {
    await readUrl(path);
  }

  /// لينك قراءة مؤقت (15 دقيقة) أو null لو المشاهد مش مسموح / الحالة انتهت.
  Future<String?> readUrl(String path) async {
    final cached = _urlCache[path];
    if (cached != null && DateTime.now().difference(cached.at) < _urlTtl) {
      return cached.url;
    }
    try {
      final response = await _db.functions.invoke(
        'media-read-url',
        body: <String, dynamic>{'path': path},
      );
      final data = response.data;
      if (response.status != 200 || data is! Map || data['url'] is! String) {
        return null;
      }
      final url = data['url'] as String;
      _urlCache[path] = (url: url, at: DateTime.now());
      return url;
    } catch (_) {
      return null;
    }
  }

  /// حذف الملف من B2.
  Future<void> delete(String path) async {
    try {
      await _db.functions.invoke(
        'media-delete',
        body: <String, dynamic>{'path': path},
      );
    } catch (_) {
      // الصف اتشال، والتنظيف الدوري هيمسح الملف لو فضل.
    }
  }
}
