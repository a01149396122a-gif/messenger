import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

/// المستخدم لغى الرفع من فقاعة التقدم. مش فشل: مفيش رسالة خطأ ولا
/// إعادة محاولة.
class UploadCancelled implements Exception {
  const UploadCancelled();
}

/// علم الإلغاء اللي فقاعة الرفع بتقلبه.
class UploadCancelToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;
}

/// رد الرفع على اللينك الموقّع.
///
/// [body] مش للزينة: B2 بيرجّع في جسم رد الـPUT نفسه `fileId` و
/// `contentLength`، يعني السيرفر أكّد استلام الأوبجكت في نفس الرحلة.
class UploadReceipt {
  const UploadReceipt({required this.status, required this.body});

  final int status;
  final String body;

  bool get ok => status >= 200 && status < 300;

  /// الحجم اللي السيرفر قال إنه استلمه، أو null لو الرد مش رد B2 الأصلي
  /// (S3-compatible مثلًا بيرجّع جسم فاضي).
  int? get confirmedSize {
    if (body.isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      final id = decoded['fileId'] ?? decoded['file_id'];
      final len = decoded['contentLength'] ?? decoded['content_length'];
      if (id is String && id.isNotEmpty && len is num) return len.toInt();
    } catch (_) {
      // جسم مش JSON: مفيش تأكيد من الرد، والتحقق بيرجع لرحلة منفصلة.
    }
    return null;
  }
}

/// رفع بايتات على لينك PUT موقّع، مع نسبة تقدم حقيقية.
///
/// قبل كده كل رفع كان بيعدّي على [HttpClient] من غير أي إشارة، فالشاشة
/// كانت بتقف على «بيتبعت…» من غير نسبة. هنا البايتات بتتقري في قطع
/// 64 ك.ب وكل قطعة بتقرأ بترفع النسبة، فالمستخدم بيشوف الحركة.
///
/// المتصفح بيستخدم `http` (fetch) اللي مش بيقول نسبة الرفع أصلًا، فالنسبة
/// بتفضل صفر وده معناه «شغال» مش «واقف».
class MediaUploader {
  const MediaUploader();

  static const int chunkBytes = 64 * 1024;

  /// اتصال واحد مشترك لكل الرفع: إنشاء HttpClient لكل ملف كان معناه
  /// مصافحة TLS جديدة مع كل صورة. العميل المشترك بيسيب الاتصال مفتوح
  /// (keep-alive) فيتستخدم تاني لو الرفع اللي بعده على نفس السيرفر.
  static final HttpClient _shared = HttpClient()
    ..idleTimeout = const Duration(seconds: 30)
    ..connectionTimeout = const Duration(seconds: 15);

  /// فواصل إعادة المحاولة بعد فشل شبكة: 3s ثم 8s ثم 20s (3 محاولات).
  static const List<Duration> retryDelays = <Duration>[
    Duration(seconds: 3),
    Duration(seconds: 8),
    Duration(seconds: 20),
  ];

  /// مهلة فحص الاتصال قبل كل إعادة محاولة.
  static const Duration pingTimeout = Duration(seconds: 3);

  /// بيرفع، وبعيد المحاولة تلقائيًا عند فشل الشبكة (مش عند رد 4xx).
  ///
  /// كل محاولة بتقف لو المستخدم لغى. الفواصل بين المحاولات بتتخطى في
  /// الاختبارات بـ[retryDelaysOverride].
  Future<UploadReceipt> put({
    required Uri url,
    required Map<String, String> headers,
    required int size,
    Uint8List? bytes,
    File? file,
    void Function(int sent, int total)? onProgress,
    UploadCancelToken? cancel,
    List<Duration>? retryDelaysOverride,
  }) async {
    final delays = retryDelaysOverride ?? retryDelays;
    var attempt = 0;
    while (true) {
      if (cancel?.isCancelled ?? false) throw const UploadCancelled();
      try {
        return await _putOnce(
          url: url,
          headers: headers,
          size: size,
          bytes: bytes,
          file: file,
          onProgress: onProgress,
          cancel: cancel,
        );
      } catch (error) {
        if (error is UploadCancelled) rethrow;
        if (!_isNetworkError(error) || attempt >= delays.length) rethrow;
        // فحص اتصال قبل ما نستنى: لو الشبكة راجعة بندخل المحاولة على طول،
        // ولو مش راجعة بنستنى الفاصل زي ما هو ونحاول برضه.
        await ping(url);
        await Future<void>.delayed(delays[attempt]);
        attempt++;
      }
    }
  }

  /// فحص اتصال خفيف: فتح اتصال TCP على نفس السيرفر بمهلة 3 ثواني.
  /// بيرجع false لو الشبكة مش موجودة، وساعتها بنستنى الفاصل ونحاول برضه.
  Future<bool> ping(Uri url, {Duration? timeout}) async {
    if (kIsWeb) return true;
    try {
      final socket = await Socket.connect(
        url.host,
        url.hasPort ? url.port : 443,
        timeout: timeout ?? pingTimeout,
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _isNetworkError(Object error) {
    if (error is SocketException) return true;
    if (error is TimeoutException) return true;
    if (error is HttpException) return true;
    if (error is HandshakeException) return true;
    return false;
  }

  Future<UploadReceipt> _putOnce({
    required Uri url,
    required Map<String, String> headers,
    required int size,
    Uint8List? bytes,
    File? file,
    void Function(int sent, int total)? onProgress,
    UploadCancelToken? cancel,
  }) async {
    if (kIsWeb) {
      final response = await http.put(
        url,
        headers: headers,
        body: bytes ?? <int>[],
      );
      onProgress?.call(1, 1);
      return UploadReceipt(status: response.statusCode, body: response.body);
    }
    // العميل مشترك ومش بيتقفل هنا: القفل بيمنع إعادة استخدام الاتصال
    // (keep-alive) في الرفع اللي بعده.
    final client = _shared;
    final request = await client.putUrl(url);
    headers.forEach(request.headers.set);
    final total = bytes?.length ?? size;
    request.headers.contentLength = total;
    final source = bytes != null
        ? _chunked(bytes)
        : (file?.openRead() ?? const Stream<List<int>>.empty());
    var sent = 0;
    var lastReported = -1;
    await request.addStream(source.map((chunk) {
      if (cancel?.isCancelled ?? false) throw const UploadCancelled();
      sent += chunk.length;
      if (total > 0) {
        // نسبة صحيحة واحدة بس، عشان ما نبعتش مئات setState على ملف كبير.
        final permille = (sent * 1000 ~/ total).clamp(0, 1000);
        if (permille != lastReported) {
          lastReported = permille;
          onProgress?.call(sent, total);
        }
      }
      return chunk;
    }));
    final response = await request.close();
    final text =
        await response.transform(const Utf8Decoder(allowMalformed: true)).join();
    return UploadReceipt(status: response.statusCode, body: text);
  }

  Stream<List<int>> _chunked(Uint8List bytes) async* {
    for (var i = 0; i < bytes.length; i += chunkBytes) {
      final end =
          i + chunkBytes > bytes.length ? bytes.length : i + chunkBytes;
      yield Uint8List.sublistView(bytes, i, end);
    }
  }
}
