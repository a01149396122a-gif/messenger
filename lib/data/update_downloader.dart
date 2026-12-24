import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'app_update.dart';

/// التنزيل اتلغى بمزاج المستخدم.
class UpdateCancelled implements Exception {
  const UpdateCancelled();
  @override
  String toString() => 'update download cancelled';
}

/// التنزيل فشل بشكل نهائي (بعد المحاولات).
class UpdateDownloadException implements Exception {
  const UpdateDownloadException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// فشل نهائي مش هيتحل بإعادة المحاولة: السيرفر رفض الطلب (4xx).
///
/// ليه نوع لوحده: إعادة المحاولة ٣ مرات على 400/403/404 بتضيّع وقت
/// المستخدم وبتسيبه على شاشة «بيتنزّل» من غير أي فايدة، والملف الجزئي
/// البايت كان بيفضل على الجهاز للأبد.
class UpdateDownloadPermanent extends UpdateDownloadException {
  const UpdateDownloadPermanent(super.message, {required this.status});
  final int status;
}

/// الملف نزل بالكامل بس مش مطابق للحجم/البصمة المنشورة.
class UpdateVerificationException implements Exception {
  const UpdateVerificationException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// مهلة الاتصال بطلب التنزيل (قبل ما السيرفر يبدأ يبعت بايتات).
const Duration downloadConnectTimeout =
    Duration(seconds: 30); // design-lint: ok (مهلة شبكة، مش حركة)

/// تنزيل الـAPK جوه التطبيق، قابل للاستكمال.
///
/// النت عند المستخدم محدود، فالتنزيل بيبدأ بس لما هو يدوس، وبيحفظ اللي نزل
/// في ملف `.part` عشان لو الاتصال قطع يكمل من نفس المكان بدل ما يبدأ من
/// الأول. قبل ما نسلم الملف للمثبّت بنتأكد إن حجمه وبصمته زي اللي منشور.
class UpdateDownloader {
  UpdateDownloader({
    http.Client? client,
    Future<Directory> Function()? directory,
    this.maxAttempts = 3,
    bool allowInsecureUrl = false,
  })  : _client = client ?? http.Client(),
        _directory = directory,
        _allowInsecureUrl = allowInsecureUrl;

  final http.Client _client;
  final Future<Directory> Function()? _directory;
  final int maxAttempts;

  /// استثناء للاختبارات بس: سيرفر الاختبار محلي على loopback وبيشتغل http
  /// من غير شهادة. التطبيق بيبني الـdownloader من غير المعامل ده خالص،
  /// ورابط التحديث نفسه جاي من `update_service` اللي بيرفض غير https.
  final bool _allowInsecureUrl;

  bool _cancelled = false;

  void cancel() => _cancelled = true;

  /// التنزيل من https بس: الملف ده بيتفتح ويتثبّت على جهاز المستخدم، ورابط
  /// http معناه إن أي حد على الشبكة يقدر يبدّل البايتات في الطريق.
  void _requireSecureUrl(AppUpdate update) {
    final Uri url = update.downloadUrl;
    if (url.host.isEmpty) {
      throw const UpdateDownloadException('رابط التحديث مش صالح.');
    }
    if (url.scheme == 'https') return;
    if (_allowInsecureUrl && url.scheme == 'http') return;
    throw const UpdateDownloadException(
      'رابط التحديث لازم يكون https — مش هننزّل ملف من رابط غير مؤمّن.',
    );
  }

  /// مفيش تنزيل من غير بصمة منشورة: الحجم لوحده مش تحقق (بايتات غلط بنفس
  /// الطول بتعدّي)، والملف بيتثبّت في الآخر على جهاز المستخدم.
  void _requirePublishedHash(AppUpdate update) {
    if (update.verifiable) return;
    throw const UpdateVerificationException(
      'مفيش بصمة SHA-256 منشورة للتحديث، فمش هننزّل ملف مش متحقق منه.',
    );
  }

  Future<Directory> _updatesDir() async {
    if (_directory != null) return _directory();
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/updates');
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> partFile(AppUpdate update) async {
    final dir = await _updatesDir();
    return File('${dir.path}/messenger-${update.build}.apk.part');
  }

  Future<File> _metaFile(AppUpdate update) async {
    final dir = await _updatesDir();
    return File('${dir.path}/messenger-${update.build}.meta.json');
  }

  /// بينزّل الملف ويرجّعه بعد ما يتحقق منه.
  ///
  /// [onProgress] بيتنده مع (النازل، الإجمالي) — الإجمالي `null` لو السيرفر
  /// مش بيقول الحجم.
  Future<File> download(
    AppUpdate update, {
    required void Function(int received, int? total) onProgress,
  }) async {
    _cancelled = false;
    // التحقق قبل أي لمسة على الملفات: مفيش تنزيل من رابط غير https ومن
    // غير بصمة منشورة نتأكد بيها إن اللي نزل هو اللي اتنشر فعلًا.
    _requireSecureUrl(update);
    _requirePublishedHash(update);
    final part = await partFile(update);
    final meta = await _metaFile(update);

    var attempt = 0;
    var completed = false;
    while (attempt < maxAttempts) {
      if (_cancelled) throw const UpdateCancelled();
      attempt++;
      try {
        await _downloadOnce(update, part, meta, onProgress);
        completed = true;
        break;
      } on UpdateCancelled {
        rethrow;
      } on UpdateVerificationException {
        // الملف نفسه غلط — مفيش فايدة من إعادة المحاولة على نفس البايتات.
        await _deleteQuietly(part);
        await _deleteQuietly(meta);
        rethrow;
      } on UpdateDownloadPermanent {
        // السيرفر رفض الطلب نفسه: مش مشكلة شبكة، فإعادة المحاولة بتضيّع
        // وقت وبتخلي الملف الجزئي البايت على الجهاز.
        await _deleteQuietly(part);
        await _deleteQuietly(meta);
        rethrow;
      } catch (_) {
        if (attempt >= maxAttempts) break;
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      }
    }
    if (!completed) {
      // بدون نص الخطأ الخام: الرسالة دي بتتعرض للمستخدم، وكانت بتوريه
      // «SocketException: ...» بالإنجليزي وأرقام لاتينية جوه جملة عربية.
      // المستخدم محتاج يعرف يعمل إيه، مش نوع الاستثناء.
      throw UpdateDownloadException(
        'التنزيل وقف بعد $attempt محاولات. جرّب تاني وهيكمّل من نفس المكان.',
      );
    }

    try {
      final verified = await verify(update, part);
      await _deleteQuietly(meta);
      return verified;
    } on UpdateVerificationException {
      // الملف نزل كامل بس مش هو اللي منشور — مش بنسيبه على الجهاز.
      await _deleteQuietly(part);
      await _deleteQuietly(meta);
      rethrow;
    }
  }

  Future<void> _downloadOnce(
    AppUpdate update,
    File part,
    File meta,
    void Function(int received, int? total) onProgress,
  ) async {
    var start = 0;
    String? etag;
    if (await part.exists()) {
      start = await part.length();
      final saved = await _readMeta(meta);
      final sameFile = saved != null && saved['url'] == update.downloadUrl.toString();
      if (sameFile) {
        etag = saved['etag'] as String?;
      } else {
        // ملف جزئي من نسخة تانية — مش هنخلط بايتات.
        await part.delete();
        start = 0;
      }
    }
    final expected = update.verification.sizeBytes;
    if (expected != null && start > expected) {
      await part.delete();
      start = 0;
    }
    if (expected != null && start == expected && expected > 0) {
      onProgress(start, expected);
      return;
    }

    // نفس الفحص تاني قبل الطلب نفسه: أي مسار بيبني الطلب ده لازم يعدّي
    // من https، حتى لو `download()` اتخطّى.
    _requireSecureUrl(update);
    final request = http.Request('GET', update.downloadUrl);
    if (start > 0) {
      request.headers['Range'] = 'bytes=$start-';
      if (etag != null && etag.isNotEmpty) {
        request.headers['If-Range'] = etag;
      }
    }
    // مهلة على الاتصال: من غيرها طلب عالق بيسيب شاشة التحديث على
    // «بيتم التنزيل» بلا نهاية (والحلقة بتعيد المحاولة على طلب عالق).
    final response = await _client.send(request).timeout(downloadConnectTimeout);

    if (response.statusCode == 416) {
      // السيرفر شايف إن الملف خلص خلاص.
      if (expected != null && start == expected && start > 0) {
        onProgress(start, expected);
        return;
      }
      // غير كده: الجزئي اللي عندنا مش من نفس الملف (أو مفيش حجم منشور
      // نتأكد بيه). قبل كده كنا بنعتبره «خلص» ونرجّعه كإنه الـAPK —
      // يعني تثبيت ملف ناقص. بنمسحه ونبدأ من الأول.
      await part.delete();
      onProgress(0, expected);
      throw const UpdateDownloadException('الملف الجزئي مش مطابق — بدأنا من الأول');
    }
    if (response.statusCode != 200 && response.statusCode != 206) {
      await response.stream.drain<void>();
      final permanent = response.statusCode >= 400 &&
          response.statusCode < 500 &&
          response.statusCode != 408 &&
          response.statusCode != 429;
      if (permanent) {
        throw UpdateDownloadPermanent(
          'السيرفر رفض تنزيل التحديث (${response.statusCode}). جرّب تاني بعد شوية أو نزّل النسخة من الموقع.',
          status: response.statusCode,
        );
      }
      throw UpdateDownloadException('السيرفر رجّع ${response.statusCode}');
    }

    var append = response.statusCode == 206 && start > 0;
    if (response.statusCode == 200 && start > 0) {
      // السيرفر رفض الاستكمال وبيبدأ من الأول — بنكتب من أول الملف.
      append = false;
      start = 0;
    }

    final responseLength = response.contentLength;
    final total = expected ??
        (responseLength == null ? null : responseLength + (append ? start : 0));

    // بنكتب بيانات الملف (الرابط والـetag) قبل التنزيل نفسه: لو الاتصال
    // قطع في النص، المحاولة الجاية تعرف إن الجزئي ده بتاع نفس الملف وتكمّل
    // منه بدل ما تمسحه وتبدأ من الأول.
    await meta.writeAsString(jsonEncode(<String, dynamic>{
      'url': update.downloadUrl.toString(),
      'etag': response.headers['etag'],
    }));

    final sink = part.openWrite(
      mode: append ? FileMode.append : FileMode.write,
    );
    var received = start;
    onProgress(received, total);
    var lastReport = DateTime.now();
    try {
      await for (final chunk in response.stream) {
        if (_cancelled) throw const UpdateCancelled();
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastReport).inMilliseconds >= 150) {
          lastReport = now;
          onProgress(received, total);
        }
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
    onProgress(received, total);

    if (total != null && received < total) {
      throw UpdateDownloadException('الاتصال قطع قبل آخر الملف');
    }
  }

  /// بيتأكد من الحجم والبصمة المنشورة، ويرجّع الملف النهائي باسم `.apk`.
  Future<File> verify(AppUpdate update, File part) async {
    final expectedSize = update.verification.sizeBytes;
    final length = await part.length();
    if (expectedSize != null && length != expectedSize) {
      throw UpdateVerificationException(
        'حجم الملف مش مطابق: نزل $length بايت والمفروض $expectedSize.',
      );
    }
    final expectedHash = update.verification.sha256;
    // التحقق إلزامي: بصمة مش منشورة (أو ناقصة) معناها إن مفيش حاجة تثبت
    // إن الملف هو اللي اتنشر، فمش بنسلّمه للمثبّت. قبل كده كان الشرط
    // `if (expectedHash != null)` — ملف من غير بصمة كان بيعدّي كإنه متحقق.
    if (expectedHash == null || expectedHash.length != 64) {
      throw const UpdateVerificationException(
        'مفيش بصمة SHA-256 منشورة للملف، فمش هنسلّمه للمثبّت.',
      );
    }
    final digest = await compute(_sha256OfFile, part.path);
    if (digest.toLowerCase() != expectedHash.toLowerCase()) {
      throw const UpdateVerificationException(
        'بصمة الملف مش مطابقة للنسخة المنشورة.',
      );
    }
    final finalFile = File(part.path.replaceFirst(RegExp(r'\.part$'), ''));
    if (await finalFile.exists()) await finalFile.delete();
    return part.rename(finalFile.path);
  }

  Future<Map<String, dynamic>?> _readMeta(File meta) async {
    try {
      if (!await meta.exists()) return null;
      final decoded = jsonDecode(await meta.readAsString());
      return decoded is Map ? decoded.cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // ملف مقفول أو مش موجود — مش مشكلة.
    }
  }
}

/// آخر بصمة وصلت من التحويل المتدفق.
class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// SHA-256 لملف كامل — بيتحسب على isolate تاني.
///
/// قبل كده كان `sha256.bind(file.openRead()).first` على الـUI isolate:
/// كل جزء بيتاخد في دورة رسائل، بس الحساب نفسه بيتراكم على نفس الإطار.
/// الملف هنا نسخة تحديث (عشرات الميجابايت)، والتحقق بيشتغل بعد ما التنزيل
/// يخلص بالظبط — يعني الشاشة بتجمّد في اللحظة اللي المستخدم مستني فيها
/// كلمة «اتنزّل». الملف بيتقرا بشرائح ميجابايت، فمفيش نسخة كاملة في
/// الذاكرة زي ما كان.
String _sha256OfFile(String path) {
  final sink = _DigestSink();
  final input = sha256.startChunkedConversion(sink);
  final file = File(path).openSync();
  try {
    while (true) {
      final chunk = file.readSync(1 << 20);
      if (chunk.isEmpty) break;
      input.add(chunk);
    }
  } finally {
    file.closeSync();
  }
  input.close();
  return sink.value?.toString() ?? '';
}
