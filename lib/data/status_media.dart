import 'media_storage.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'image_compressor.dart';
import 'image_metadata_stripper.dart';
import 'media_cache.dart';

/// بيشيل اللينكات المنتهية، ولو لسه فوق السقف بيشيل الأقدم.
/// دالة نقية عشان تتست من غير شبكة ولا Supabase.
void pruneUrlCache(
  Map<String, ({String url, DateTime at})> cache,
  DateTime now,
  Duration ttl,
  int maxEntries,
) {
  cache.removeWhere((_, value) => now.difference(value.at) >= ttl);
  if (cache.length <= maxEntries) return;
  final entries = cache.entries.toList()
    ..sort((a, b) => a.value.at.compareTo(b.value.at));
  final excess = cache.length - maxEntries;
  for (var i = 0; i < excess; i++) {
    cache.remove(entries[i].key);
  }
}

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
  const StatusMediaTooLarge({this.limit});

  /// الحد اللي اتطبّق فعلًا (بايت)، عشان الرسالة تقول الرقم الصح بدل نص ثابت.
  final int? limit;
}

/// نوع MIME منظّف: الجزء اللي قبل أول `;`، trim، lowercase، و`image/jpg`
/// بيتحوّل `image/jpeg`.
///
/// ليه: #64 بيوقّع هيدرز الـPUT كلها (`allHeaders: true`). لو الموبايل بعت
/// `audio/mp4; codecs=...` أو `image/jpg`، السيرفر بيوقّع النوع المنضّف
/// والعميل بيبعت التاني → 403 SignatureDoesNotMatch على كل رفع.
String normalizeMime(String raw) {
  final String value = raw.split(';').first.trim().toLowerCase();
  if (value == 'image/jpg') return 'image/jpeg';
  return value;
}

/// أنواع #64 مش عارفها: بتترد 415، فبنرفضها قبل ما ننادي `media-upload-url`.
///
/// GIF اتشال من القايمة دي: السيرفر بقى بيقبله في الحالة (`image/gif` في
/// `STATUS_MIME`)، والشات كان بيقبله من زمان — فالحالة والشات بقوا نفس
/// القاعدة.
const Set<String> unsupportedStatusTypes = <String>{
  'video/x-matroska',
  'video/3gpp',
  'video/x-msvideo',
  'image/heic',
};

/// حد الصورة والـGIF في الحالة: ١٥ ميجا — نفس رقم السيرفر (١٥,٧٢٨,٦٤٠).
///
/// كان في العميل ١٥٠ ميجا (حد الميديا العام)، فصورة ٤٠ ميجا كانت بتترفع
/// كلها وتترفض بعدين من `media-verify`. والرقم ده هو اللي بيتقال للمستخدم
/// في الرسالة، مش نص ثابت.
const int statusImageMaxBytes = 15 * 1024 * 1024;

/// رسالة الرفض للنوع ده، أو null لو النوع مسموح.
///
/// GIF ممنوع نهائيًا بقرار المستخدم، فليلته رسالة مختلفة عن باقي الأنواع.
String? statusTypeRejection(String rawMime) {
  final String mime = normalizeMime(rawMime);
  if (unsupportedStatusTypes.contains(mime)) {
    return 'النوع ده مش مدعوم في الحالة. المسموح: صور JPEG أو PNG أو WebP '
        'أو GIF، وفيديو MP4 أو MOV أو WebM.'; // numerals-lint: ok (أسماء صيغ)
  }
  return null;
}

/// نوع غير مدعوم في الحالة: بيترفض قبل أي نداء للسيرفر.
class StatusMediaUnsupported implements Exception {
  const StatusMediaUnsupported(this.message);

  final String message;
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
  final given = declared == null ? null : normalizeMime(declared);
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
  final mime = declared == null ? '' : normalizeMime(declared);
  return mime.startsWith('video/');
}

/// فشل رفع الملف نفسه (مش فشل حفظ الصف). الشاشة بتعرض رسالة مختلفة عنه.
class StatusMediaUploadException implements Exception {
  StatusMediaUploadException(this.step, this.status);

  final String step;
  final int status;

  /// المستخدم لغى النشر (أو الشاشة اتقفلت) والرفع اتقطع قبل ما الصف يتكتب.
  bool get isCancelled => step == 'aborted';

  @override
  String toString() => 'StatusMediaUploadException($step, $status)';
}

/// مقبض إلغاء لرفع حالة.
///
/// رفع الملف مش بيتلغي لوحده: الـFuture اللي بيبعت الـPUT بيكمّل لحد ما
/// الشبكة ترد، فلو الشاشة قالت «فشل» بعد مهلة، الصف كان بيتكتب بعدها
/// والحالة تتنشر من غير ما المستخدم يعرف (ولو جرّب تاني تبقى حالتين).
/// الكائن ده بيقفل اتصال الـHTTP فورًا، فالرفع بيتقطع فعلًا ومفيش صف
/// بيتكتب بعد الإلغاء.
class StatusUploadAbort {
  final Completer<void> _done = Completer<void>();
  http.Client? _client;

  bool get isAborted => _done.isCompleted;

  void _attach(http.Client client) {
    _client = client;
    if (isAborted) client.close();
  }

  /// بيقطع الرفع الجاري (لو فيه) ويمنع أي خطوة بعده.
  void abort() {
    if (!_done.isCompleted) _done.complete();
    _client?.close();
  }
}

/// سقف زمني لرفع ملف واحد: ٤٥ ثانية للخطوات الإدارية + وقت الرفع على أرضية
/// ٩٦ ك.ب/ث، بحد أقصى ٣٠ دقيقة. (design-lint: ok — مهلة شبكة، مش حركة)
Duration statusUploadTimeoutFor(int bytes) {
  const int uploadFloorBytesPerSecond = 96 * 1024;
  const Duration overhead =
      Duration(seconds: 45); // design-lint: ok (مهلة شبكة، مش حركة)
  const Duration cap =
      Duration(minutes: 30); // design-lint: ok (مهلة شبكة، مش حركة)
  if (bytes <= 0) return overhead;
  final uploadSeconds = (bytes / uploadFloorBytesPerSecond).ceil();
  final total = Duration(seconds: overhead.inSeconds + uploadSeconds);
  return total > cap ? cap : total;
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

  /// المسار: status/<uid>/<مفتاح ASCII>.
  ///
  /// المفتاح بيتولّد في [asciiStorageKey] مش من الاسم: الحروف العربية في
  /// مفاتيح S3/B2 الموقّعة بتعمل SignatureDoesNotMatch.
  static String pathFor({required String uid, required String name}) {
    final String key = asciiStorageKey(name);
    // القيد في جدول `statuses` على طول المسار 300 حرف: بنحصر الـstem
    // (والامتداد ASCII صغير أصلًا) قبل التركيب.
    final int dot = key.lastIndexOf('.');
    final String stem = dot > 0 ? key.substring(0, dot) : key;
    final String ext = dot > 0 ? key.substring(dot) : '';
    final String capped = stem.length > maxKeyStem ? stem.substring(0, maxKeyStem) : stem;
    return '$folder/$uid/$capped$ext';
  }

  /// أقصى طول للـstem في مفتاح الحالة.
  static const int maxKeyStem = 80;

  /// بيرفع الملف ويرجّع المسار. أي فشل بيرمي استثناء برسالة مفهومة.
  ///
  /// [abort] بيقطع الرفع فورًا لو المستخدم لغى أو الشاشة اتقفلت؛ بعد
  /// الإلغاء مفيش أي خطوة تانية بتتنفذ (ولا حفظ الصف).
  Future<String> upload({
    required String uid,
    required StatusMediaBytes media,
    StatusUploadAbort? abort,
  }) async {
    if (abort?.isAborted ?? false) {
      throw StatusMediaUploadException('aborted', 0);
    }
    // الفحص قبل أي نداء: الأنواع اللي #64 مش عارفها بترد 415، وGIF ممنوع
    // بقرار المستخدم.
    final String mime = normalizeMime(media.mime);
    final String? rejection = statusTypeRejection(mime);
    if (rejection != null) throw StatusMediaUnsupported(rejection);
    // الحد قبل أي نداء: الفحص المتأخر بيخلي المستخدم يستنى رفع كامل عشان
    // يشوف «النشر فشل» من غير رقم.
    final bool isVideo = media.isVideo || isVideoFile(media.name, declared: mime);
    if (!isVideo && media.size > statusImageMaxBytes) {
      throw const StatusMediaTooLarge(limit: statusImageMaxBytes);
    }
    final path = pathFor(uid: uid, name: media.name);

    // مهلة على النداء الإداري: من غيرها لو الدالة علّقت (شبكة بطيئة أو
    // سيرفر واقف) الشاشة تفضل على «بيتم النشر» للأبد.
    final signed = await _db.functions
        .invoke(
          'media-upload-url',
          body: <String, dynamic>{
            'path': path,
            'content_type': mime,
            'size': media.size,
          },
        )
        .timeout(statusUploadTimeoutFor(media.size));
    final data = signed.data;
    if (signed.status != 200 || data is! Map || data['url'] is! String) {
      throw StatusMediaUploadException('upload-url', signed.status);
    }
    // النوع اللي السيرفر وقّع بيه هو اللي بيتبعت في الهيدر — مش نوع
    // الموبايل. أي فرق بينهم = 403 SignatureDoesNotMatch.
    final String signedType = data['content_type'] is String
        ? normalizeMime(data['content_type'] as String)
        : mime;

    if (abort?.isAborted ?? false) {
      throw StatusMediaUploadException('aborted', 0);
    }

    // تجريد الميتاداتا قبل الرفع: مسار الضغط بيجرّدها، بس لو الضغط رجع
    // null (صيغة مش مدعومة أو صورة صغيرة) البايتات الخام كانت بتتبعت زي
    // ما هي — ومعاها GPS والكاميرا والموديل في EXIF. الحالة بترفع صور
    // من كاميرا الموبايل، فده أخطر مكان يتسرّب فيه موقع المستخدم.
    final Uint8List payloadBytes =
        ImageMetadataStripper.supports(mime)
            ? (ImageMetadataStripper.strip(media.bytes) ?? media.bytes)
            : media.bytes;
    // PUT على لينك B2 مباشرة — بدون توكن، اللينك نفسه هو التصريح.
    // package:http شغال على الويب والموبايل بنفس الكود.
    //
    // عميل خاص بكل رفع: الإلغاء أو المهلة بيقفلوه، فالطلب بيتقطع فعلًا
    // ومش بيكمّل في الخلفية بعد ما الشاشة تكون قالت للمستخدم إنه فشل.
    final client = http.Client();
    abort?._attach(client);
    final http.Response response;
    try {
      response = await client
          .put(
            Uri.parse(data['url'] as String),
            headers: <String, String>{'Content-Type': signedType},
            body: payloadBytes,
          )
          .timeout(statusUploadTimeoutFor(media.size));
    } on TimeoutException {
      client.close();
      throw StatusMediaUploadException('put-timeout', 0);
    } catch (_) {
      client.close();
      if (abort?.isAborted ?? false) {
        throw StatusMediaUploadException('aborted', 0);
      }
      rethrow;
    } finally {
      client.close();
    }
    if (abort?.isAborted ?? false) {
      throw StatusMediaUploadException('aborted', 0);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StatusMediaUploadException('put', response.statusCode);
    }

    // التحقق من الحجم: 200 = مقبول، 413 = الأوبجكت اتشال.
    final verified = await _db.functions
        .invoke(
          'media-verify',
          body: <String, dynamic>{'path': path},
        )
        .timeout(statusUploadTimeoutFor(media.size));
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
  static const Duration _urlTtl =
      Duration(minutes: 5); // design-lint: ok (مؤقت أو مهلة، مش حركة)

  /// سقف عدد اللينكات المحفوظة. اللينك بيموت بعد 5 دقايق منطقيًا، بس
  /// الخريطة نفسها ما كانتش بتتفضّى أبدًا: كل حالة بتتفتح بتسيب مدخل
  /// للأبد = تسريب ذاكرة بطيء على الجلسات الطويلة (جهاز 2 جيجا).
  static const int maxCachedUrls = 200;

  /// بيمسح كاش اللينكات — مع كاش الميديا ومع تسجيل الخروج.
  /// عصر الكاش: أي قراءة شغالة بعد المسح ما تكتبش في الخريطة الجديدة.
  static int _cacheEpoch = 0;

  static void clearUrlCache() {
    _cacheEpoch++;
    _urlCache.clear();
  }

  static bool _clearRegistered = false;

  static void _registerClearOnce() {
    if (_clearRegistered) return;
    _clearRegistered = true;
    MediaCache.registerMemoryCache(clearUrlCache);
  }

  /// بيسخّن لينك حالة قبل ما تتعرض (العارض بينادي عليه للحالة الجاية).
  Future<void> warmUrl(String path) async {
    await readUrl(path);
  }

  /// لينك قراءة مؤقت (15 دقيقة) أو null لو المشاهد مش مسموح / الحالة انتهت.
  Future<String?> readUrl(String path) async {
    _registerClearOnce();
    final cached = _urlCache[path];
    if (cached != null && DateTime.now().difference(cached.at) < _urlTtl) {
      return cached.url;
    }
    final int epoch = _cacheEpoch;
    try {
      final response = await _db.functions
          .invoke(
            'media-read-url',
            body: <String, dynamic>{'path': path},
          )
          .timeout(const Duration(seconds: 15)); // design-lint: ok (مهلة شبكة، مش حركة)
      final data = response.data;
      if (response.status != 200 || data is! Map || data['url'] is! String) {
        return null;
      }
      final url = data['url'] as String;
      // الكاش اتمسح (خروج/تبديل حساب) وهو بينتظر: النتيجة دي بتاعة جلسة
      // قديمة ومش بتتحفظ.
      if (epoch != _cacheEpoch) return url;
      final now = DateTime.now();
      pruneUrlCache(_urlCache, now, _urlTtl, maxCachedUrls);
      _urlCache[path] = (url: url, at: now);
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
