import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'media_service.dart';
import 'permission_service.dart';
import '../design/numerals.dart';

/// عميل HTTP واحد لرفع/تنزيل صور البروفايل (نفس سبب media_cache).
final HttpClient _sharedHttp = HttpClient();

/// مهلة رفع صورة البروفايل (اتصال + إرسال + استقبال الرد).
const Duration avatarUploadTimeout =
    Duration(seconds: 45); // design-lint: ok (مهلة شبكة، مش حركة)

/// صورة مرفوضة برسالة جاهزة للمستخدم (حجم/نوع/صلاحية).
class AvatarRejected implements Exception {
  const AvatarRejected(this.message);
  final String message;

  @override
  String toString() => 'AvatarRejected: $message';
}

/// فشل مؤقت (شبكة/سيرفر) — إعادة المحاولة ممكنة.
class AvatarUploadFailed implements Exception {
  const AvatarUploadFailed(this.detail);
  final String detail;

  @override
  String toString() => 'AvatarUploadFailed: $detail';
}

/// المسار اللي بيتخزن في `profiles.avatar_url`.
///
/// **مسار تخزين، مش لينك**: اللينك بيتجاب وقت العرض من `media-read-url`
/// وبيموت بعد ١٥ دقيقة، فلو خزّناه في الصف كل الصور بتبوظ بعد ربع ساعة.
///
/// الشكل: `avatar/<uid>/<timestamp>.jpg` — نفس شكل مسار المرفقات
/// (`chat/<chat_id>/<uid>/<file>`) بس بجذر `avatar` لأن الصورة مش جوه محادثة.
String avatarPathFor(String uid, {DateTime? at}) {
  final stamp = (at ?? DateTime.now()).millisecondsSinceEpoch;
  return 'avatar/$uid/$stamp.jpg';
}

/// رفع/حذف صورة البروفايل. منفصل في واجهة عشان الاختبارات تشتغل من غير
/// شبكة، والشاشة متعرفش حاجة عن B2.
abstract class AvatarUploader {
  /// بيرفع الصورة ويرجّع مسارها بعد ما `media-verify` يأكّد الحجم.
  Future<String> upload({required String uid, required Uint8List jpeg});

  /// بيشيل الصورة القديمة (أحسن جهد: فشلها مش بيمنع تغيير الصورة).
  Future<void> delete(String path);
}

/// التنفيذ الحقيقي: `media-upload-url` → PUT على B2 → `media-verify`.
class B2AvatarUploader implements AvatarUploader {
  B2AvatarUploader({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const int limitBytes = 2 * 1024 * 1024;
  static const String contentType = 'image/jpeg';

  @override
  Future<String> upload({required String uid, required Uint8List jpeg}) async {
    if (uid.isEmpty) {
      throw const AvatarRejected('مش قادر أرفع الصورة: مفيش حساب.');
    }
    final path = avatarPathFor(uid);
    final signed = await _invoke(
      'media-upload-url',
      <String, dynamic>{
        'path': path,
        'content_type': contentType,
        'size': jpeg.length,
      },
      jpeg.length,
    );
    final data = signed.data;
    if (signed.status != 200 || data is! Map || data['url'] is! String) {
      throw AvatarRejected(_messageFor(data, signed.status));
    }
    final url = Uri.parse(data['url'] as String);
    final headers = <String, String>{
      'Content-Type': contentType,
      if (data['headers'] is Map)
        for (final entry in (data['headers'] as Map).entries)
          entry.key.toString(): entry.value.toString(),
    };

    if (kIsWeb) {
      // المتصفح: PUT بالبايتس، وContent-Length بيتحدد تلقائيًا.
      headers.removeWhere((name, _) => name.toLowerCase() == 'content-length');
      final res = await http.put(url, headers: headers, body: jpeg);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw AvatarUploadFailed('upload ${res.statusCode}');
      }
      return await _verify(path, jpeg);
    }
    final client = _sharedHttp;
    try {
      // مهل على الخطوات التلاتة: من غيرها رفع صورة البروفايل كان ممكن
      // يعلّق للأبد (سوكت مفتوح ومفيش رد)، والشاشة تفضل على «بيتم الرفع».
      final request = await client.putUrl(url).timeout(avatarUploadTimeout);
      headers.forEach(request.headers.set);
      request.headers.contentLength = jpeg.length;
      request.add(jpeg);
      final response = await request.close().timeout(avatarUploadTimeout);
      await response.drain<void>().timeout(avatarUploadTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AvatarUploadFailed('upload ${response.statusCode}');
      }
    } on AvatarUploadFailed {
      rethrow;
    } catch (e) {
      throw AvatarUploadFailed('$e');
    }

    return _verify(path, jpeg);
  }

  /// الحجم الحقيقي هو اللي بيتأكد هنا: 200 معناها «الحجم مقبول»،
  /// و413 معناها إن الأوبجكت اتشال خلاص.
  Future<String> _verify(String path, Uint8List jpeg) async {
    final verified = await _invoke(
      'media-verify',
      <String, dynamic>{'path': path},
      jpeg.length,
    );
    final verifyData = verified.data;
    final ok =
        verified.status == 200 && verifyData is Map && verifyData['ok'] == true;
    if (!ok) {
      throw AvatarRejected(_messageFor(verifyData, verified.status));
    }
    return path;
  }

  @override
  Future<void> delete(String path) async {
    if (path.isEmpty) return;
    try {
      await _client.functions.invoke(
        'media-delete',
        body: <String, dynamic>{'path': path},
      );
    } catch (_) {
      // الصورة القديمة ممكن تكون اتشالت خلاص — مش سبب نفشّل التغيير
    }
  }

  /// النداء بيرمي `FunctionException` على أي رد غير 2xx، فبنحوّلها هنا
  /// لرسالة مفهومة بدل ما الشاشة تقول «الرفع فشل» من غير سبب.
  Future<FunctionResponse> _invoke(
    String function,
    Map<String, dynamic> body,
    int size,
  ) async {
    try {
      return await _client.functions.invoke(function, body: body);
    } on FunctionException catch (error) {
      final details = error.details;
      throw AvatarRejected(_messageFor(details, error.status, size: size));
    }
  }

  String _messageFor(Object? data, int status, {int size = 0}) {
    final code = data is Map ? '${data['error'] ?? ''}' : '';
    switch (code) {
      case 'file_too_large':
        return 'الصورة كبيرة أوي. جرّب صورة تانية أصغر.';
      case 'unsupported_type':
        return 'الصيغة دي مش مسموحة لصورة البروفايل.';
      case 'missing_size':
        return 'مش قادر أرفع الصورة: حجمها مش معروف. جرّب تختارها تاني.';
      case 'invite_required':
        return 'حسابك لسه مش مفعّل، فمش قادر يرفع صورة.';
      case 'not_your_folder':
      case 'not_a_member':
        return 'مش مسموح ترفع الصورة دي على الحساب ده.';
      case 'oversize_deleted':
        return 'الصورة كبيرة أوي، واتشالت من السيرفر. جرّب صورة أصغر.';
      case 'not_found':
        return 'الرفع مكمّلش للآخر. جرّب تاني.';
    }
    if (status == 413) {
      final verified = data is Map ? data['size'] : null;
      final kb = verified is int && verified > 0
          ? ' (${Ar.number((verified / 1024).round())} ك.ب)'
          : '';
      return 'الصورة كبيرة أوي$kb. جرّب صورة تانية أصغر.';
    }
    if (status == 404) return 'الرفع مكمّلش للآخر. جرّب تاني.';
    if (status == 401 || status == 403) {
      return 'مش مسموح ترفع الصورة دي على الحساب ده.';
    }
    return 'الرفع فشل ($status). جرّب تاني.';
  }
}

/// كل حاجة صورة البروفايل: الاختيار، القص المربع، الضغط، والرفع.
class AvatarService {
  AvatarService({AvatarUploader? uploader})
      : uploader = uploader ?? B2AvatarUploader();

  static final AvatarService instance = AvatarService();

  /// الحد الأقصى للصورة النهائية (مربع 512×512).
  static const int maxDimension = 512;

  /// أقل من ٢٠٠ ك.ب — الحد اللي المستخدم طلبه.
  static const int maxBytes = 200 * 1024;

  final AvatarUploader uploader;

  final ImagePicker _picker = ImagePicker();

  /// خطّاف للاختبارات: الضغط بيستخدم بلجن أصلي مش موجود في اختبارات
  /// الودجت، فبنستبدله في الاختبار.
  static Future<Uint8List> Function(Uint8List bytes, int size, int quality)?
      debugCompressor;

  /// اختيار صورة من المعرض أو الكاميرا. بيرجّع الملف الخام (من غير قص).
  Future<File?> pick({required ImageSource source}) async {
    // الكاميرا محتاجة إذن وقت التشغيل قبل فتح كاميرا النظام.
    if (source == ImageSource.camera &&
        !await PermissionService.instance.ensureCamera()) {
      throw const CameraPermissionDenied();
    }
    final picked = await _picker.pickImage(
      source: source,
      // بنكبّرها أكتر من ٥١٢ عن قصد: القص بياخد جزء من الصورة، ولازم
      // يفضل تفاصيل كفاية للجزء اللي هيتقص.
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 95,
    );
    if (picked == null) return null;
    return File(picked.path);
  }

  /// نفس [pick] بس بيرجّع البايتس — الطريق الوحيد اللي بيشتغل في المتصفح.
  Future<Uint8List?> pickBytes({required ImageSource source}) async {
    // نفس إذن الكاميرا قبل فتحها.
    if (source == ImageSource.camera &&
        !await PermissionService.instance.ensureCamera()) {
      throw const CameraPermissionDenied();
    }
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 95,
    );
    if (picked == null) return null;
    return picked.readAsBytes();
  }

  /// ضغط الصورة لـ JPEG مربع ٥١٢ وأقل من ٢٠٠ ك.ب.
  ///
  /// بننزّل الجودة بالتدريج، وبعدين المقاس، لحد ما توصل تحت الحد. لو
  /// لسه كبيرة بعد كل ده، بنرفض برسالة واضحة بدل ما نرفع صورة هتترفض
  /// من السيرفر.
  Future<Uint8List> compress(Uint8List bytes) async {
    for (final size in <int>[maxDimension, 448, 384]) {
      for (final quality in <int>[85, 75, 65, 55]) {
        final out = await _compress(bytes, size, quality);
        if (out.isNotEmpty && out.length <= maxBytes) return out;
      }
    }
    final last = await _compress(bytes, 320, 50);
    if (last.isNotEmpty && last.length <= maxBytes) return last;
    // المتصفح: `flutter_image_compress` مش مضمون على كل المتصفحات، وكل
    // المحاولات بترجع فاضية. الأصل نفسه لو أصغر من الحد بيتحوّل زي ما هو
    // (مربّع أصلًا من شاشة القص) بدل ما المسار كله يفشل برسالة.
    if (kIsWeb && bytes.isNotEmpty && bytes.length <= maxBytes) return bytes;
    throw const AvatarRejected('مش قادر أصغّر الصورة دي. جرّب صورة تانية.');
  }

  Future<Uint8List> _compress(Uint8List bytes, int size, int quality) async {
    final hook = debugCompressor;
    if (hook != null) return hook(bytes, size, quality);
    try {
      final out = await FlutterImageCompress.compressWithList(
        bytes,
        minWidth: size,
        minHeight: size,
        quality: quality,
        format: CompressFormat.jpeg,
      );
      return out;
    } catch (_) {
      return Uint8List(0);
    }
  }

  /// بيرفع الصورة النهائية ويرجّع مسارها.
  Future<String> upload({required String uid, required Uint8List jpeg}) async {
    if (jpeg.length > maxBytes) {
      throw const AvatarRejected(
          'الصورة كبيرة أوي — لازم تكون أقل من ٢٠٠ ك.ب.');
    }
    return uploader.upload(uid: uid, jpeg: jpeg);
  }

  Future<void> delete(String path) => uploader.delete(path);

  /// نص الحجم للعرض في الشاشة (اختياري).
  static String sizeLabel(int bytes) {
    if (bytes < 1024) return '${Ar.number(bytes)} بايت';
    if (bytes < 1024 * 1024) {
      return '${Ar.number((bytes / 1024).round())} ك.ب';
    }
    return '${Ar.digits((bytes / (1024 * 1024)).toStringAsFixed(1))} م.ب';
  }

  /// بيانات الـ base64 للاختبارات فقط (مش مستخدمة في التطبيق).
  static String debugDescribe(Uint8List bytes) =>
      base64Encode(bytes).length.toString();
}
