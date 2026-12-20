import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'media_service.dart';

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

  /// بيرفع الصورة ويرجّع المسار. أي فشل بيرمي استثناء برسالة مفهومة.
  Future<String> upload({
    required String uid,
    required PickedMedia media,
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
      throw StateError('media-upload-url failed (${signed.status})');
    }

    // PUT على لينك B2 مباشرة — بدون توكن، اللينك نفسه هو التصريح.
    final bytes = media.bytes;
    if (bytes != null) {
      final res = await http.put(
        Uri.parse(data['url'] as String),
        headers: <String, String>{'Content-Type': media.mime},
        body: bytes,
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw StateError('upload failed (${res.statusCode})');
      }
      final verifiedWeb = await _db.functions.invoke(
        'media-verify',
        body: <String, dynamic>{'path': path},
      );
      if (verifiedWeb.status != 200) {
        throw StateError('media-verify failed (${verifiedWeb.status})');
      }
      return path;
    }
    final client = HttpClient();
    try {
      final request = await client.putUrl(Uri.parse(data['url'] as String));
      request.headers.contentType = ContentType.parse(media.mime);
      request.headers.contentLength = media.size;
      await request.addStream(media.file.openRead());
      final response = await request.close();
      await response.drain<void>();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError('upload failed (${response.statusCode})');
      }
    } finally {
      client.close();
    }

    // التحقق من الحجم: 200 = مقبول، 413 = الأوبجكت اتشال.
    final verified = await _db.functions.invoke(
      'media-verify',
      body: <String, dynamic>{'path': path},
    );
    if (verified.status != 200) {
      throw StateError('media-verify failed (${verified.status})');
    }
    return path;
  }

  /// لينك قراءة مؤقت (15 دقيقة) أو null لو المشاهد مش مسموح / الحالة انتهت.
  Future<String?> readUrl(String path) async {
    try {
      final response = await _db.functions.invoke(
        'media-read-url',
        body: <String, dynamic>{'path': path},
      );
      final data = response.data;
      if (response.status != 200 || data is! Map || data['url'] is! String) {
        return null;
      }
      return data['url'] as String;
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
