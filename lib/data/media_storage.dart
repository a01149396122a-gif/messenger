import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'media_failure.dart';
import 'media_service.dart';
import 'media_stalled.dart';
import 'media_url_cache.dart';
import 'wall_clock.dart';
import 'put_bytes_stub.dart' if (dart.library.js_interop) 'put_bytes_web.dart';
import 'video_media.dart';

/// لينك قراءة مؤقت لمرفق.
///
/// [provider] و [expiresAt] مش زينة: المزوّد ممكن يتغير (Supabase ← B2)
/// واللينك بيموت. أي كود بيستخدم اللينك لازم يعرف الاتنين.


class MediaUrl {
  const MediaUrl({
    required this.url,
    required this.provider,
    required this.expiresAt,
    this.clock = const SystemClock(),
  });

  /// لينك موقّع جديد: وقت الانتهاء بيتحسب من [clock] مش من `DateTime.now()`،
  /// عشان الاختبار يقدر يغطّي «اللينك مات» بمدة قصيرة.
  factory MediaUrl.signed({
    required String url,
    required String provider,
    required Clock clock,
    required Duration lifetime,
  }) =>
      MediaUrl(
        url: url,
        provider: provider,
        expiresAt: clock.now().add(lifetime),
        clock: clock,
      );

  final String url;
  final String provider;
  final DateTime expiresAt;

  /// الساعة اللي [expired] بيقيس عليها (بتتحقن في الاختبار).
  final Clock clock;

  bool get expired => clock.now().isAfter(expiresAt);
}

/// فشل قراءة مرفق مع سبب مفهوم.
///
/// قبل كده كل فشل كان بيرجع null، فالشاشة ماكانتش تقدر تفرّق بين «مفيش
/// نت» و«المسار مش موجود على الحساب الصح» و«الحساب مش مضبوط». السبب
/// بيتسجّل مع الصورة في الكاش وبيوصل للمستخدم كـ«تعذّر التحميل».
class MediaReadFailure implements Exception {
  const MediaReadFailure(this.reason);

  final String reason;

  @override
  String toString() => 'MediaReadFailure: $reason';
}

/// مساحة التخزين خلصت (B2 بيرجّع 403 ومعه `storage_cap_exceeded`).
///
/// فشل دائم: إعادة المحاولة بنفس الملف هتفشل بنفس الشكل، والفرق عن خطأ
/// الشبكة إن المستخدم لازم يعرف السبب الحقيقي بدل «مفيش نت».
class MediaStorageFull implements Exception {
  const MediaStorageFull();

  /// الرسالة اللي بتوصل للمستخدم.
  static const String message =
      'مساحة التخزين خلصت — الملف مش هينفع يترفع دلوقتي';
}

/// رفض من دالة الرفع برسالة جاهزة للمستخدم (حجم ناقص، نوع مش مسموح،
/// ملف أكبر من الحد). فشل دائم: إعادة المحاولة بنفس الملف هتفشل بنفس
/// السبب، فالمستخدم لازم يشوف السبب الحقيقي.
class MediaUploadRejected implements Exception {
  const MediaUploadRejected(this.message);

  final String message;

  @override
  String toString() => 'MediaUploadRejected: $message';
}

/// الرفع خلص بس `media-verify` ما أكّدش الأوبجكت (حالة غير 200، أو
/// `ok != true`، أو مهلة).
///
/// مش فشل دائم — إعادة المحاولة ممكن تنجح — بس **لازم يظهر للمستخدم**:
/// قبل كده كان `StateError` عام، فالشريط يقف عند ١٠٠٪ والنص «فشل رفع
/// الملف» من غير سبب، أو يقف ساكت خالص لحد المهلة.
class MediaVerifyFailed implements Exception {
  const MediaVerifyFailed([
    this.detail,
    this.reason = MediaVerifyFailure.unknown,
  ]);

  /// تفصيل تقني للّوج بس (كود الخطأ وحالة HTTP) — مش للعرض.
  final String? detail;

  /// سبب الفشل اللي السيرفر رجّعه، مترجم لنوع.
  final MediaVerifyFailure reason;

  /// الرسالة اللي بتوصل للمستخدم.
  static const String message =
      'الملف اترفع بس السيرفر ما أكّدش استلامه — جرّب تاني';

  /// الرسالة الإنسانية حسب السبب. كود الخطأ نفسه مابيوصلش للمستخدم —
  /// بيروح في [detail] للّوج بس.
  String get userMessage => switch (reason) {
        MediaVerifyFailure.notFound =>
          'الملف مش موجود على التخزين بعد الرفع — جرّب ترفعه تاني',
        MediaVerifyFailure.notConfigured =>
          'التخزين مش مظبوط على السيرفر — كلّم الدعم',
        MediaVerifyFailure.headFailed =>
          'التخزين مش راد دلوقتي — جرّب تاني بعد شوية',
        MediaVerifyFailure.notAllowed => 'مش مسموح ترفع الملف ده هنا',
        MediaVerifyFailure.tooLarge => 'الملف أكبر من الحد المسموح',
        MediaVerifyFailure.sizeMismatch =>
          'الملف ما اترفعش كامل — جرّب تبعته تاني',
        MediaVerifyFailure.unknown => message,
      };

  @override
  String toString() =>
      'MediaVerifyFailed${detail == null ? '' : ': $detail'}';
}

/// أكواد `media-verify` (`supabase/functions/media-verify/index.ts`)
/// محوّلة لأسباب يفهمها الكلاينت.
enum MediaVerifyFailure {
  notFound,
  /// الحجم على B2 مختلف عن اللي الكلاينت قاله — رفع اتقطع أو ناقص.
  sizeMismatch,
  notConfigured,
  headFailed,
  notAllowed,
  tooLarge,
  unknown,
}

/// تحويل كود الخطأ الراجع من الدالة لنوع. الأكواد نفسها في `index.ts`:
/// `not_found` / `storage_not_configured` / `head_failed` /
/// `not_a_member` / `not_your_folder` / `invite_required` /
/// `not_signed_in` / `oversize_deleted`.
MediaVerifyFailure mediaVerifyFailureFrom(String? code) =>
    switch (code?.trim().toLowerCase()) {
      'not_found' => MediaVerifyFailure.notFound,
      'storage_not_configured' => MediaVerifyFailure.notConfigured,
      'head_failed' => MediaVerifyFailure.headFailed,
      'not_a_member' ||
      'not_your_folder' ||
      'invite_required' ||
      'not_signed_in' =>
        MediaVerifyFailure.notAllowed,
      'oversize_deleted' => MediaVerifyFailure.tooLarge,
      'size_mismatch' => MediaVerifyFailure.sizeMismatch,
      _ => MediaVerifyFailure.unknown,
    };

/// تخزين المرفقات.
///
/// القاعدة اللي كل حاجة مبنية عليها: **هوية المرفق هي المسار**
/// (`chat/<chat_id>/<user_id>/<file>`)، مش اللينك. اللينك بيتجاب وقت
/// الحاجة وبيموت بعد 15 دقيقة، فمينفعش يتخزن في كاش ولا في صف رسالة.
///
/// المزوّد الحالي Supabase. لما B2 يتفعّل، التنفيذ بيتغيّر من غير ما
/// تلمس أي شاشة، لأن كل الشاشات بتتكلم مع الواجهة دي أو مع المسار.
/// الرفع اتلغى من المستخدم — مش خطأ، فمفيش رسالة فشل ولا إعادة محاولة.
class UploadCancelled implements Exception {
  const UploadCancelled();
}

/// توكن إلغاء الرفع.
///
/// الواجهة بتقفله لما المستخدم يدوس ✕ على الفقاعة، والرفع بيسجّل فيه
/// اللي محتاج يقفله (سوكت الـHttpClient على الموبايل). أي رفع بيشوف
/// [throwIfCancelled] بيرمي [UploadCancelled]، فالبايتات بتبطل تتحوّل
/// والرسالة المؤقتة بتتشال من الشات.
class UploadCancelToken {
  bool _cancelled = false;
  final List<void Function()> _hooks = <void Function()>[];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final void Function() hook in List<void Function()>.of(_hooks)) {
      try {
        hook();
      } catch (_) {
        // خطّاف إغلاق فشل: الإلغاء نفسه حصل، والمحاولة التانية مش هتنفع.
      }
    }
    _hooks.clear();
  }

  void onCancel(void Function() hook) {
    if (_cancelled) {
      hook();
      return;
    }
    _hooks.add(hook);
  }

  void throwIfCancelled() {
    if (_cancelled) throw const UploadCancelled();
  }
}

abstract class MediaStorage {
  /// بيرفع ويرجّع المسار (مش اللينك).
  ///
  /// [onProgress] بياخد نسبة من 0 لـ1 كل ما جزء من الملف يتمشّى — الشاشة
  /// بتعرضها كنسبة مئوية بدل سبينر مالوش آخر.
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  });

  /// لينك قراءة صالح 15 دقيقة، أو null لو مش قادر.
  Future<MediaUrl?> readUrl(String path);

  /// بايتات المرفق، أو null لو مش موجود / مش قادر.
  ///
  /// الكاش بيعتمد على ده بدل ما ينزّل بـ Supabase SDK مباشرة، وإلا كل
  /// الميديا بتبقى محتاجة الباكت القديم.
  Future<List<int>?> download(String path);

  /// حذف المرفق. عند B2 ده نداء للسيرفر، مش حذف من العميل.
  Future<void> delete(String path);

  /// بيمسح لينك القراءة المحفوظ للمسار، لو الطبقة دي بتكاش.
  ///
  /// بيتنادى لما لينك محفوظ يرجع ٤٠٣: إعادة الطلب من غير المسح بترجّع نفس
  /// اللينك الميت. الافتراضي «مفيش كاش»، فالطبقات اللي مش بتكاش مش مضطرة
  /// تعمل حاجة.
  Future<void> forgetSignedUrl(String path) async {
    // مفيش كاش في الطبقة دي.
  }
}

/// التنفيذ الحالي: باكت Supabase.
class SupabaseMediaStorage implements MediaStorage {
  SupabaseMediaStorage({
    SupabaseClient? client,
    this.bucket = 'chat-media',
    this.clock = const SystemClock(),
    MediaUrlCache? urlCache,
  })  : _client = client ?? Supabase.instance.client,
        urlCache = urlCache ?? MediaUrlCache(storeId: 'supabase');

  final SupabaseClient _client;
  final String bucket;

  /// كاش لينكات القراءة الموقّعة بتاعة الطبقة دي.
  final MediaUrlCache urlCache;

  /// الساعة اللي وقت انتهاء اللينك بيتحسب عليها.
  final Clock clock;

  /// اللينكات بتعيش 15 دقيقة زي ما هتعيش على B2 — نفس السلوك في
  /// الاتنين معناه إن تجربة "اللينك مات" بتتصلح قبل التحويل مش بعده.
  static const Duration readUrlLifetime = Duration(minutes: 15); // design-lint: ok (مؤقت أو مهلة، مش حركة)

  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  }) async {
    cancel?.throwIfCancelled();
    final safeName = media.name.replaceAll(RegExp(r'[^\w\.\-]+'), '_');
    final path =
        '$chatId/$uid/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    final storage = _client.storage.from(bucket);
    final options = FileOptions(contentType: media.mime, upsert: false);
    final bytes = media.bytes;
    if (bytes != null) {
      await storage.uploadBinary(path, bytes, fileOptions: options);
    } else {
      await storage.upload(path, media.file, fileOptions: options);
    }
    onProgress?.call(1);
    return path;
  }

  @override
  Future<List<int>?> download(String path) async {
    try {
      final bytes = await _client.storage.from(bucket).download(path);
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<MediaUrl?> readUrl(String path) async {
    // نفس فكرة B2: اللينك صالح ١٥ دقيقة، فإعادة استخدامه أرخص من توقيع
    // جديد — والتوقيع على سوبابيز محلي ولسه بيتكرر مع كل عرض.
    final MediaUrlCache cache = urlCache;
    await cache.ensureRestored();
    final CachedSignedUrl? cached = cache.lookup(path, now: clock.now());
    if (cached != null) {
      return MediaUrl(
        url: cached.url,
        provider: cached.provider,
        expiresAt: cached.expiresAt,
        clock: clock,
      );
    }
    try {
      final signed = await _client.storage
          .from(bucket)
          .createSignedUrl(path, readUrlLifetime.inSeconds);
      if (signed.isEmpty) return null;
      final MediaUrl media = MediaUrl.signed(
        url: signed,
        provider: 'supabase',
        clock: clock,
        lifetime: readUrlLifetime,
      );
      cache.store(
        path,
        url: media.url,
        provider: media.provider,
        expiresAt: media.expiresAt,
        now: clock.now(),
      );
      return media;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> delete(String path) async {
    await _client.storage.from(bucket).remove(<String>[path]);
  }

  @override
  Future<void> forgetSignedUrl(String path) async {
    urlCache.remove(path);
  }
}

/// تنفيذ B2: التطبيق بيطلب من السيرفر لينك PUT موقّع، وبعدين بيرفع
/// البايتات عليه. الهوية لسه المسار، والسيرفر هو اللي بيقرر مين له حق
/// الرفع (بيتحقق من الجلسة والعضوية ومقطع المستخدم في المسار).
///
/// لسه مش مفعّل: الدوال مش منشورة. الكود مكتوب عشان التحويل يبقى سطر
/// واحد، وأي فشل بيرجع خطأ واضح بدل ما يبعت بايتات لمكان مش موجود.
/// مفتاح تخزين ASCII بالكامل: `<timestamp>_<seq>_<rand8>.<ext>`.
///
/// ليه مش اسم الملف: الحروف غير الـASCII في مفاتيح S3/B2 الموقّعة بتبقى
/// مصدر شائع لـSignatureDoesNotMatch — ترميز `%D8` مقابل `%d8`، وNFC/NFD
/// بين aws4fetch و`Uri` في Dart. الاسم الأصلي بيفضل في `metadata['name']`
/// وفي الواجهة والحفظ، فالمستخدم مش شايف أي فرق.
String asciiStorageKey(String name) {
  final String ext = _asciiExtension(name);
  final int stamp = DateTime.now().millisecondsSinceEpoch;
  final int seq = _storageKeySeq++;
  return '${stamp}_${seq}_${_randomAscii(8)}$ext';
}

int _storageKeySeq = 0;

final Random _keyRandom = Random();

/// امتداد ASCII بحروف صغيرة، أو `.bin` لو مفيش امتداد صالح.
String _asciiExtension(String name) {
  final String safe = B2MediaStorage.sanitizeUploadName(name);
  final int dot = safe.lastIndexOf('.');
  if (dot <= 0 || dot == safe.length - 1) return '.bin';
  final String ext = safe.substring(dot + 1).toLowerCase();
  if (!RegExp(r'^[a-z0-9]{1,8}$').hasMatch(ext)) return '.bin';
  return '.$ext';
}

String _randomAscii(int length) {
  const String alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final StringBuffer buffer = StringBuffer();
  for (var i = 0; i < length; i++) {
    buffer.write(alphabet[_keyRandom.nextInt(alphabet.length)]);
  }
  return buffer.toString();
}

class B2MediaStorage implements MediaStorage {
  B2MediaStorage({
    SupabaseClient? client,
    this.clock = const SystemClock(),
    MediaUrlCache? urlCache,
  })  : _client = client ?? Supabase.instance.client,
        urlCache = urlCache ?? MediaUrlCache(storeId: 'b2');

  /// كاش لينكات القراءة الموقّعة بتاعة الطبقة دي.
  final MediaUrlCache urlCache;

  final SupabaseClient _client;

  /// الساعة اللي وقت انتهاء اللينك بيتحسب عليها.
  final Clock clock;

  static const Duration readUrlLifetime = Duration(minutes: 15); // design-lint: ok (مؤقت أو مهلة، مش حركة)

  /// نفس شكل المسار الحالي بالحرف — مفيش حاجة في العميل بتتغير.
  static String pathFor({
    required String chatId,
    required String uid,
    required String name,
  }) {
    return 'chat/$chatId/$uid/${asciiStorageKey(name)}';
  }

  /// اسم الملف اللي بيدخل مسار التخزين (خط دفاع قبل [asciiStorageKey]).
  ///
  /// الباك إند بيرفض المسارات اللي فيها `?` `#` `%` `\` أو محارف تحكّم،
  /// وأي مقطع نقطي (`.` / `..`) — فملف اسمه «report#1.pdf» كان بيوقف
  /// الرفع. التنظيف هنا **بس** عند بناء المسار: الاسم المعروض للمستخدم
  /// في الواجهة بيفضل زي ما هو.
  static String sanitizeUploadName(String name) {
    // 1) نفصل الامتداد عشان يفضل سليم.
    final int dot = name.lastIndexOf('.');
    final bool hasExt = dot > 0 && dot < name.length - 1;
    var stem = hasExt ? name.substring(0, dot) : name;
    var ext = hasExt ? name.substring(dot) : '';

    // 2) المحارف الممنوعة بتتحوّل لشرطة سفلية.
    stem = stem.replaceAll(_forbiddenPathChars, '_');
    ext = ext.replaceAll(_forbiddenPathChars, '_');

    // 3) المسافة والرموز التانية زي ما كانت (شكل المسار القديم).
    stem = stem.replaceAll(RegExp(r'[^\w\.\-]+'), '_');
    ext = ext.replaceAll(RegExp(r'[^\w\.\-]+'), '_');

    // 4) نقط بادئة: «...» أو «..» ما يبقوش مقطع نقطي، والنتيجة ما تكونش
    // فاضية.
    stem = stem.replaceFirst(RegExp(r'^\.+'), '');
    if (stem.isEmpty) stem = 'file';
    if (stem == '.' || stem == '..') stem = 'file';

    // 5) الامتداد ما يكونش نقط لوحده.
    if (ext == '.' || ext == '..') ext = '';

    return '$stem$ext';
  }

  /// `?` `#` `%` `\` ومحارف التحكّم (C0 وDEL).
  static final RegExp _forbiddenPathChars =
      RegExp(r'[?#%\\\x00-\x1F\x7F]');

  /// مدة السكوت اللي بعدها الرفع بيتلغى.
  ///
  /// على شبكة بتتنقل (واي فاي ← ٤G) السوكت بيفضل مفتوح والبايتات بتقف:
  /// الطلب مش بيرجع خطأ ولا بيكمّل. من غير الحد ده الرفع بيعلّق للأبد،
  /// والشريط بيقف عند نسبة، والطابور كله بيتقفل وراه.
  static const Duration stallTimeout = Duration(seconds: 45); // design-lint: ok (مهلة شبكة، مش حركة)

  /// مهلة الرد بعد ما البايتات تخلص (السيرفر يستقبل ويأكد).
  static const Duration responseTimeout = Duration(seconds: 60); // design-lint: ok (مهلة شبكة، مش حركة)

  /// مهلة نداءات الدوال (لينك الرفع والتحقق).
  static const Duration functionTimeout = Duration(seconds: 30); // design-lint: ok (مهلة شبكة، مش حركة)

  /// بيحوّل ستريم الملف لستريم بيفشل لو مفيش بايت مشي [timeout].
  ///
  /// `Stream.timeout` بيقيس الوقت بين حدث وحدث، وده بالظبط اللي محتاجينه:
  /// رفع بطيء بس شغال مش مشكلة، رفع واقف هو المشكلة.
  @visibleForTesting
  static Stream<List<int>> withStallTimeout(
    Stream<List<int>> source,
    Duration timeout,
  ) =>
      source.timeout(
        timeout,
        onTimeout: (EventSink<List<int>> sink) =>
            sink.addError(MediaStalled(timeout.inSeconds)),
      );

  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  }) async {
    cancel?.throwIfCancelled();
    final path = pathFor(chatId: chatId, uid: uid, name: media.name);
    final signed = await _uploadFunction(
      'media-upload-url',
      <String, dynamic>{
        'path': path,
        'content_type': media.mime,
        'size': media.size,
      },
      size: media.size,
    ).timeout(functionTimeout);
    final data = signed.data;
    if (signed.status != 200 || data is! Map || data['url'] is! String) {
      throw StateError('media-upload-url returned an invalid response');
    }
    final url = Uri.parse(data['url'] as String);
    // **نفس القيمة اللي التوقيع اتعمل بيها.** `media-upload-url` بيقصّ
    // الجزء اللي بعد `;` (بيوقّع على `audio/ogg`)، وهنا كنا بنبعت النوع
    // الخام (`audio/ogg;codecs=opus`). B2 بيقارن الهيدر بالتوقيع فبيرفض
    // الـPUT — وده اللي بيكسر رفع الصوت على الويب (النوع اللي بيتولد هناك
    // بيبقى فيه `;codecs=opus`).
    final headers = <String, String>{
      'Content-Type': media.mime.split(';').first.trim(),
      if (data['headers'] is Map)
        for (final entry in (data['headers'] as Map).entries)
          entry.key.toString(): entry.value.toString(),
    };

    final bytes = media.bytes;
    if (bytes != null) {
      // المتصفح بيحدد Content-Length بنفسه. ممنوع نفرضه يدويًا.
      headers.removeWhere((name, _) => name.toLowerCase() == 'content-length');
      final response = await putBytesWithProgress(
        url,
        headers,
        bytes,
        onProgress,
      );
      // على الويب مفيش طريقة نقفل XHR من هنا، فالإلغاء بيتحقق بعد الرد:
      // الفقاعة بتتشال فورًا وقت الضغط، والباقي بيتجاهل.
      cancel?.throwIfCancelled();
      if (!response.ok) {
        _throwPutError(response.status, response.body, media.size,
            limit: _limitFor(media));
      }
    } else {
      // عميل مخصص للرفع ده: لما نلغيه (close(force: true)) السوكت
      // بيتقفل فعلًا والبايتات بتبطل تتحوّل. العميل المشترك كان بيسيب
      // الطلب معلّق على السوكت القديم.
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 20); // design-lint: ok (مهلة شبكة، مش حركة)
      // الإلغاء بيقفل السوكت بالقوة: الطلب المعلّق بيتقفل والبايتات بتبطل
      // تتحوّل بدل ما تكمّل في الخلفية بعد ما المستخدم لغى.
      cancel?.onCancel(() => client.close(force: true));
      try {
        final request = await client.putUrl(url);
        headers.forEach(request.headers.set);
        request.headers.contentLength = media.size;
        await request.addStream(
          _countingStream(
            withStallTimeout(media.file.openRead(), stallTimeout),
            media.size,
            onProgress,
          ),
        );
        final response = await request.close().timeout(responseTimeout);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          if (response.statusCode == 413) {
            await response.drain<void>();
            throw MediaTooLarge(media.size, limit: _limitFor(media));
          }
          String body = '';
          try {
            body = await response
                .transform(const Utf8Decoder(allowMalformed: true))
                .join();
          } catch (_) {
            // جسم مش مقروء: بنكمّل بالحالة بس.
          }
          _throwPutError(response.statusCode, body, media.size,
              limit: _limitFor(media));
        }
        await response.drain<void>();
      } finally {
        // إغلاق قسري: أي طلب لسه معلّق على العميل ده بيتقفل ومش بيفضل
        // شغّال في الخلفية بعد ما رجعنا خطأ للمستخدم.
        client.close(force: true);
      }
    }
    cancel?.throwIfCancelled();
    // خروج المسار من upload هو اللي بيسمح ببعت الرسالة. ما نرجعوش
    // غير بعد ما السيرفر يتأكد من حجم الأوبجكت نفسه في B2.
    final verified = await _uploadFunction(
      'media-verify',
      // الحجم المعلَن لازم يروح للسيرفر عشان يقارنه بالحجم الحقيقي على B2.
      // من غيره الدالة بتقيس الوجود والحد الأقصى بس، ورفع اتقطع (١٢ بايت
      // من صورة، أو ١٢ ميجا كلها أصفار) بيعدّي كأنه نجاح.
      <String, dynamic>{'path': path, 'size': media.size},
      size: media.size,
    ).timeout(functionTimeout);
    final result = verified.data;
    if (verified.status != 200 || result is! Map || result['ok'] != true) {
      // كود الخطأ من الدالة بيتحوّل لرسالة إنسانية؛ الكود نفسه في
      // `detail` للّوج بس.
      final String? code =
          result is Map ? result['error']?.toString() : null;
      throw MediaVerifyFailed(
        code == null ? 'status ${verified.status}' : '$code (status ${verified.status})',
        mediaVerifyFailureFrom(code),
      );
    }
    onProgress?.call(1);
    return path;
  }

  /// ستريم بيبلّغ بنسبة اللي اتكتب فعلًا في السوكت.
  ///
  /// `addStream` مش بيرجّع تقدّم، فالعدّ بيحصل هنا على كل chunk قبل ما
  /// يتسلّم — الرقم بيعكس اللي اتبعت فعلًا مش تقدير زمني.
  static Stream<List<int>> _countingStream(
    Stream<List<int>> source,
    int total,
    void Function(double progress)? onProgress,
  ) async* {
    if (onProgress == null || total <= 0) {
      yield* source;
      return;
    }
    var sent = 0;
    await for (final chunk in source) {
      sent += chunk.length;
      onProgress((sent / total).clamp(0.0, 1.0));
      yield chunk;
    }
  }

  /// حد النوع للمرفق — نفس جدول `MediaService.limitFor` (صور ٢٠٠،
  /// فيديو ١٥٠، مستند ٥٠، صوت ٢٥، نص ٥) عشان رسالة الخطأ تقول الرقم الصح.
  static int _limitFor(PickedMedia media) =>
      MediaService.limitFor(mime: media.mime, isVideo: media.isVideo);

  Never _throwPutError(int status, String body, int size, {int? limit}) {
    if (status == 413) throw MediaTooLarge(size, limit: limit);
    final lower = body.toLowerCase();
    if (status == 403 &&
        (lower.contains('storage_cap_exceeded') ||
            lower.contains('storage cap') ||
            lower.contains('cap exceeded'))) {
      throw const MediaStorageFull();
    }
    throw StateError('B2 upload failed ($status)');
  }

  Future<FunctionResponse> _uploadFunction(
    String function,
    Map<String, dynamic> body, {
    required int size,
  }) async {
    try {
      return await _client.functions.invoke(function, body: body);
    } on FunctionException catch (error) {
      final details = error.details;
      final code = details is Map ? details['error'] : null;
      if (error.status == 413) {
        final verifiedSize = details is Map ? details['size'] : null;
        // `media-upload-url` بيرجّع حد النوع نفسه (`limit_bytes`) مع الـ413،
        // فبنستخدمه في الرسالة بدل ما نقول الرقم الأعلى لأي ملف.
        final limitBytes = details is Map ? details['limit_bytes'] : null;
        throw MediaTooLarge(
          verifiedSize is int ? verifiedSize : size,
          limit: limitBytes is int ? limitBytes : null,
        );
      }
      if (error.status == 400 && code == 'missing_size') {
        throw const MediaUploadRejected(
          'مش قادر أرفع الملف: حجمه مش معروف. جرّب تختاره تاني.',
        );
      }
      if (error.status == 415 && code == 'unsupported_type') {
        throw const MediaUploadRejected(
          'النوع ده مش مسموح في المحادثة. جرّب صورة أو ملف تاني.',
        );
      }
      if (error.status == 403) {
        if (code == 'invite_required') {
          throw const MediaUploadRejected(
              'فعّل حسابك بكود دعوة عشان تقدر تبعت ملفات.');
        }
        if (code == 'storage_cap_exceeded') throw const MediaStorageFull();
        throw const MediaUploadRejected(
            'مش مسموح لك ترفع ملفات في المحادثة دي.');
      }
      rethrow;
    }
  }

  /// مش override: `MediaStorage` مش بتعرّف الدالة دي — دي تفصيلة
  /// داخلية لـB2 (الـSupabase بيقرأ عن طريق الـSDK مباشرة).
  Future<FunctionResponse> _invokeReadUrl(String path) {
    return _client.functions.invoke(
      'media-read-url',
      body: <String, dynamic>{'path': path},
    ).timeout(functionTimeout);
  }

  // ===== تجميع طلبات اللينك في نداء واحد =====
  //
  // كل فقاعة ميديا كانت بتعمل نداء `media-read-url` لوحدها: فتحة محادثة
  // فيها ٨ صور = ٨ نداءات، كل واحد من ٦٥٧ لـ٢٤٦٨ مللي (اتقاس على 341)،
  // ~١٤.٨ ثانية شغل مجمّع. الطلبات دي بتوصل في نفس اللحظة (الفقاعات بتبني
  // مع بعض)، فبنجمعها في نافذة قصيرة وبعدها نداء واحد بـ`paths`.
  //
  // **اللي بيتوفّر بالظبط:** المصادقة (`getUser`) وفحص `is_allowed` وفحص
  // عضوية كل المحادثات — مرة واحدة للمجموعة بدل مرة لكل مسار. اللي لسه
  // بيتنفّذ لكل مسار: `media_slot_for` (نداء قاعدة، مش شبكة خارجية) والتوقيع
  // (`aws4fetch`، كريبتو محلي). التوفير الحقيقي هو ما بيتشال من رحلة الشبكة
  // والـcold start بتاع الدالة، مش إن الشغل كله بقى واحد.
  //
  // الفشل معزول: مسار مالوش لينك في الرد (أو النداء المجمّع نفسه مش منشور
  // على السيرفر) بيرجع للمسار الفردي بالحرف — نفس الأخطاء ونفس الرسائل
  // اللي العميل متعوّد عليها.
  static const Duration batchWindow = Duration(milliseconds: 25);
  static const int batchMaxPaths = 20;

  final Map<String, Completer<MediaUrl?>> _pendingUrls =
      <String, Completer<MediaUrl?>>{};
  Timer? _batchTimer;

  /// خطّافات للاختبارات بس: بدل النداء المجمّع الحقيقي وبدل المسار الفردي.
  /// الإنتاج مبيلمسهمش (بيفضلوا null).
  @visibleForTesting
  Future<Map<String, MediaUrl>> Function(List<String> paths)?
      debugInvokeReadUrls;

  @visibleForTesting
  Future<MediaUrl?> Function(String path)? debugReadUrlSingle;

  /// خطّاف النداء المجمّع الحقيقي (اللي بيرمي `MediaReadFailure` عند ٤٠١).
  @visibleForTesting
  Future<Map<String, MediaUrl>> Function(List<String> paths)?
      debugInvokeReadUrlChunk;

  /// طلبات اللينك الشغّالة دلوقتي، لكل مسار: من لحظة الطلب لحد ما الرد
  /// يرجع. الدفعة نفسها بتاخد ٣٠٠–٢٠٠٠ مللي، والدفعة اللي بتتبعت بتفضّي
  /// `_pendingUrls` فورًا — فأي طلب لنفس المسار في الوقت ده كان بيفتح
  /// دفعة تانية. دوسة «حاول تاني» واحدة كانت بتطلّع ٤ طلبات لنفس الملف:
  /// اتنين بشكل `paths` (دفعتين) واتنين بشكل `path` (سقوط للمسار الفردي
  /// بعد فشل الدفعة).
  final Map<String, Future<MediaUrl?>> _inFlightUrls =
      <String, Future<MediaUrl?>>{};

  /// فشل **مجموعة** (جلسة ميتة، أو الدالة ردّت بخطأ عام) لنفس المسار،
  /// لنافذة قصيرة.
  ///
  /// **المشكلة اللي بيقفلها:** دوسة واحدة على «حاول تاني» كانت بتطلّع ٤
  /// طلبات لنفس الملف: تحميل بيفشل، الفقاعة بتتبني من جديد (زرار التحميل
  /// جوّها + `retryToken` من برّه) فتحميل تاني بيبدأ بعد ما الأول خلص.
  /// `_inFlightUrls` بتلم المتزامن بس، فالمتتالي كان بيعدّي — وكل واحد
  /// بيعمل نداء مجمّع، وبعده نداء فردي لكل مسار.
  ///
  /// النافذة على **فشل المجموعة** بس: ده فشل مش خاص بالمسار (جلسة أو
  /// صلاحية)، فإعادة الطلب في نفس الثانية مش هتنجح، ومفيش داعي نضرب
  /// السيرفر تاني. فشل مسار واحد أو `null` من غير سبب مالوش علاقة —
  /// إعادة المحاولة الحقيقية (`_signedUrlWithRetry`) لازم تفضل شغالة.
  static const Duration duplicateFailureWindow =
      Duration(seconds: 1); // design-lint: ok (مؤقت أو مهلة، مش حركة)
  final Map<String, ({DateTime at, MediaReadFailure error, StackTrace? stack})>
      _recentFailures = <
          String, ({DateTime at, MediaReadFailure error, StackTrace? stack})>{};

  @override
  Future<MediaUrl?> readUrl(String path) async {
    // المفتاح مقصوص زي ما السيرفر بيقصّ المسار قبل ما يقارن: مسار فيه
    // مسافة زيادة كان بيبقى نداء تاني لنفس الملف.
    final key = path.trim();
    // الكاش قبل أي حاجة: لينك لسه صالح معناه صفر نداءات — لا تجميع، ولا
    // توقيع، ولا انتظار. ده اللي بيخلّي الدخول والخروج من الشات مابيعيدش
    // تحميل نفس الصورة.
    final MediaUrlCache cache = urlCache;
    await cache.ensureRestored();
    final CachedSignedUrl? cached = cache.lookup(key, now: clock.now());
    if (cached != null) {
      return MediaUrl(
        url: cached.url,
        provider: cached.provider,
        expiresAt: cached.expiresAt,
        clock: clock,
      );
    }
    final running = _inFlightUrls[key];
    if (running != null) return running;
    final recent = _recentFailures[key];
    if (recent != null &&
        clock.now().difference(recent.at) < duplicateFailureWindow) {
      return Future<MediaUrl?>.error(recent.error, recent.stack);
    }
    final future = _queueUrl(key);
    _inFlightUrls[key] = future;
    unawaited(future.then((MediaUrl? url) {
      _recentFailures.remove(key);
      if (url != null) _rememberSignedUrl(key, url);
    }, onError: (Object error, StackTrace stack) {
      if (error is! MediaReadFailure) return;
      if (_recentFailures.length > 200) {
        final DateTime cutoff =
            clock.now().subtract(duplicateFailureWindow);
        _recentFailures
            .removeWhere((String _, dynamic value) => value.at.isBefore(cutoff));
      }
      _recentFailures[key] = (at: clock.now(), error: error, stack: stack);
    }));
    return future.whenComplete(() {
      if (identical(_inFlightUrls[key], future)) _inFlightUrls.remove(key);
    });
  }

  /// بيحفظ اللينك اللي رجع من السيرفر (مجمّع أو فردي) عشان المرة الجاية
  /// متدفعش توقيع تاني.
  void _rememberSignedUrl(String key, MediaUrl media) {
    urlCache.store(
      key,
      url: media.url,
      provider: media.provider,
      expiresAt: media.expiresAt,
      now: clock.now(),
    );
  }

  /// الطلب بيدخل نافذة التجميع (٢٥ مللي) وبعدها نداء واحد لكل الدفعة.
  Future<MediaUrl?> _queueUrl(String key) {
    final pending = _pendingUrls[key];
    if (pending != null) return pending.future;
    final completer = Completer<MediaUrl?>();
    _pendingUrls[key] = completer;
    _batchTimer ??= Timer(batchWindow, () {
      _batchTimer = null;
      unawaited(_flushUrlBatch());
    });
    return completer.future;
  }

  /// بتقفل **كل** Completer في الدفعة، مهما حصل: أي استثناء برّه مسار
  /// المسار الفردي (فك رد، ساعة، أي حاجة) كان بيسيب الفقاعات بتلف للأبد
  /// بدل ما تفشل وتقول حاجة.
  Future<void> _flushUrlBatch() async {
    final batch = Map<String, Completer<MediaUrl?>>.from(_pendingUrls);
    _pendingUrls.clear();
    if (batch.isEmpty) return;
    var resolved = const <String, MediaUrl>{};
    try {
      resolved = await _invokeReadUrls(batch.keys.toList());
    } catch (error, stack) {
      // جلسة ميتة: كل مسار في الدفعة هيرجع نفس الـ401، فالسقوط للمسار
      // الفردي كان بيضاعف الطلبات الفاشلة بدل ما يقول للمستخدم إن جلسته
      // خلصت. الفشل بيتوزّع على كل الـCompleters عشان مفيش فقاعة تفضل
      // معلّقة على «بتحمّل».
      if (error is MediaReadFailure) {
        // النداء المجمّع بيرمي `MediaReadFailure` لما الفشل يخص **كل**
        // المسارات (جلسة ميتة، أو الدالة ردّت بخطأ عام). السقوط للمسار
        // الفردي ساعتها بيضاعف الطلبات الفاشلة بدل ما يقول السبب.
        for (final completer in batch.values) {
          if (!completer.isCompleted) completer.completeError(error, stack);
        }
        return;
      }
      resolved = const <String, MediaUrl>{};
    }
    try {
      for (final entry in batch.entries) {
        final done = resolved[entry.key];
        if (done != null) {
          if (!entry.value.isCompleted) entry.value.complete(done);
          continue;
        }
        unawaited(_resolveOne(entry.key, entry.value));
      }
    } catch (error, stack) {
      // مستحيل تقريبًا، بس لو حصل: مفيش Completer بيفضل مفتوح.
      for (final completer in batch.values) {
        if (!completer.isCompleted) completer.completeError(error, stack);
      }
    }
  }

  Future<void> _resolveOne(String path, Completer<MediaUrl?> completer) async {
    try {
      final hook = debugReadUrlSingle;
      final media = hook != null ? await hook(path) : await _readUrlSingle(path);
      if (!completer.isCompleted) completer.complete(media);
    } catch (error, stack) {
      if (!completer.isCompleted) completer.completeError(error, stack);
    }
  }

  /// النداء المجمّع: لينك لكل مسار نجح. أي فشل (نسخة قديمة من الدالة،
  /// شبكة، ٤٠١) بيرجّع خريطة فاضية وكل مسار يمشي لوحده.
  Future<Map<String, MediaUrl>> _invokeReadUrls(List<String> paths) async {
    final hook = debugInvokeReadUrls;
    if (hook != null) return hook(paths);
    final out = <String, MediaUrl>{};
    for (var start = 0; start < paths.length; start += batchMaxPaths) {
      final int end = start + batchMaxPaths < paths.length
          ? start + batchMaxPaths
          : paths.length;
      out.addAll(await _invokeReadUrlChunk(paths.sublist(start, end)));
    }
    return out;
  }

  Future<Map<String, MediaUrl>> _invokeReadUrlChunk(List<String> chunk) async {
    final hook = debugInvokeReadUrlChunk;
    if (hook != null) return hook(chunk);
    final body = <String, dynamic>{'paths': chunk};
    FunctionResponse response;
    try {
      response = await _client.functions
          .invoke('media-read-url', body: body)
          .timeout(functionTimeout);
      if (response.status == 401) {
        // تجديد واحد قبل الحكم: توكن منتهي والعميل لسه ما جددّوش مش
        // «جلسة ميتة».
        Session? refreshed;
        try {
          refreshed = (await _client.auth.refreshSession()).session;
        } catch (_) {
          refreshed = null;
        }
        if (refreshed != null) {
          response = await _client.functions
              .invoke('media-read-url', body: body)
              .timeout(functionTimeout);
        }
        if (response.status == 401) {
          throw const MediaReadFailure('read_url_401_not_signed_in');
        }
      }
    } on MediaReadFailure {
      rethrow;
    } catch (_) {
      // شبكة أو الدالة مش منشورة: السقوط للمسار الفردي هو الصح هنا.
      return const <String, MediaUrl>{};
    }
    if (response.status != 200) return const <String, MediaUrl>{};
    final data = response.data;
    if (data is Map && data['error'] is String) {
      // رد ٢٠٠ ومعاه `error`: الفشل للمجموعة كلها (جلسة، صلاحية، خطأ
      // عام). السقوط للمسار الفردي كان بيعمل طلب فاشل زيادة لكل مسار.
      throw MediaReadFailure('read_url_${response.status}_${data['error']}');
    }
    if (data is! Map || data['results'] is! List) {
      return const <String, MediaUrl>{};
    }
    final out = <String, MediaUrl>{};
    for (final row in data['results'] as List) {
      if (row is! Map) continue;
      final path = row['path'];
      final url = row['url'];
      if (path is! String || url is! String || url.isEmpty) continue;
      out[path] = MediaUrl.signed(
        url: url,
        provider: 'b2',
        clock: clock,
        lifetime: readUrlLifetime,
      );
    }
    return out;
  }

  Future<MediaUrl?> _readUrlSingle(String path) async {
    FunctionResponse response;
    try {
      response = await _invokeReadUrl(path);
      // 401 معناه إن توكن الجلسة مات (التطبيق قعد في الخلفية، أو التليفون
      // صحّى من نوم). قبل كده كان بيطلع «الملف مش راضي ينزل» لكل ميديا،
      // والحل إننا نجدّد الجلسة مرة ونعيد الطلب بدل ما نستسلم.
      if (response.status == 401) {
        final refreshed = await _client.auth.refreshSession();
        if (refreshed.session != null) {
          response = await _invokeReadUrl(path);
        }
      }
    } on FunctionException catch (error) {
      // الحالة والكود من الرد نفسه: قبل كده أي استثناء كان بيتحوّل لـ
      // «read_url_network»، فخطأ 500 بـslot_lookup_failed كان مستحيل
      // يتشخّص من السبب المسجّل في الكاش.
      final details = error.details;
      final code = details is Map ? details['error'] : null;
      throw MediaReadFailure(
        'read_url_${error.status}${code == null ? '' : '_$code'}',
      );
    } catch (_) {
      throw const MediaReadFailure('read_url_network');
    }
    final data = response.data;
    if (response.status != 200 || data is! Map || data['url'] is! String) {
      final code = data is Map ? data['error'] : null;
      throw MediaReadFailure(
        'read_url_${response.status}${code == null ? '' : '_$code'}',
      );
    }
    return MediaUrl.signed(
      url: data['url'] as String,
      provider: 'b2',
      clock: clock,
      lifetime: readUrlLifetime,
    );
  }

  /// قراءة الملف من B2 كبايتات (الكاش هو اللي بيتصرف في التخزين على الجهاز).
  @override
  Future<List<int>?> download(String path) async {
    // الفشل بيطلع كـ[MediaReadFailure] عشان الكاش يسجّل السبب.
    final media = await readUrl(path);
    if (media == null) return null;
    http.Response response = await _downloadBytes(media.url);
    if (response.statusCode == 403 || response.statusCode == 404) {
      // لينك محفوظ مش مقبول: يا إما فات معاده قبل ما الساعة المحلية تحس
      // (ساعة الجهاز اتظبطت، أو اللينك اتوقّع على ساعة تانية)، يا إما
      // الحالة/الرسالة اللي كانت بتسمح بالقراءة اتشالت. بيتشال من الكاش
      // ويتوقّع واحد جديد — **مرة واحدة بس**: لو الجديد كمان رجع ٤٠٣،
      // الفشل بيطلع للمستخدم بسببه بدل loop على السيرفر.
      urlCache.remove(path.trim());
      final retry = await readUrl(path);
      if (retry == null) return null;
      response = await _downloadBytes(retry.url);
    }
    if (response.statusCode != 200) {
      throw MediaReadFailure('download_${response.statusCode}');
    }
    return response.bodyBytes;
  }

  Future<http.Response> _downloadBytes(String url) async {
    try {
      // `http` مش `HttpClient`: التنزيل ده بيتنفّذ على الويب كمان،
      // و`HttpClient` من `dart:io` بيرمي في المتصفح — فكاش الميديا كان
      // بيعدّي على الويب من غير ما يخزّن أي حاجة أصلًا.
      return await http.get(Uri.parse(url)).timeout(functionTimeout);
    } catch (_) {
      // فشل شبكة أو مهلة: السبب لازم يوصل للكاش مش null صامت.
      throw const MediaReadFailure('download_network');
    }
  }

  @override
  Future<void> delete(String path) async {
    final response = await _client.functions.invoke(
      'media-delete',
      body: <String, dynamic>{'path': path},
    );
    if (response.status != 200) {
      throw StateError('media-delete failed (${response.status})');
    }
  }

  @override
  Future<void> forgetSignedUrl(String path) async {
    urlCache.remove(path.trim());
  }
}

/// المزوّد الشغال: الكتابة على B2، والقراءة من B2 وبعدين سوبابيز.
///
/// السبب في القراءة المزدوجة: كل الميديا اللي اترفعت قبل التحويل مسارها
/// موجود في باكت سوبابيز بس. لو قريت من B2 لوحده، كل الصور القديمة
/// بتختفي من الشات.
class FallbackMediaStorage implements MediaStorage {
  FallbackMediaStorage({MediaStorage? primary, MediaStorage? legacy})
      : _primary = primary ?? B2MediaStorage(),
        _legacy = legacy ?? SupabaseMediaStorage();

  final MediaStorage _primary;
  final MediaStorage _legacy;

  /// المسارات اللي جرّبنا عليها الباكت القديم. محاولة واحدة لكل مسار عشان
  /// مايبقاش فيه لوب بين المصدرين على نفس الملف.
  final Set<String> _legacyTried = <String>{};

  // التطبيق القديم كان بيحفظ <chatId>/<uid>/<name> من غير بادئة.
  // الدالة الجديدة بترفض الشكل ده قبل ما ترجع URL، فاقراه من الباكت القديم.
  bool _isLegacyChatPath(String path) =>
      !path.startsWith('status/') &&
      !path.startsWith('avatar/') &&
      path.split('/').length == 3;

  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  }) =>
      _primary.upload(
        chatId: chatId,
        uid: uid,
        media: media,
        onProgress: onProgress,
        cancel: cancel,
      );

  @override
  Future<MediaUrl?> readUrl(String path) async {
    // مسار مش مسار (اسم ملف لوحده مثلًا): مفيش داعي ننده السيرفر أصلًا،
    // لأن الرد معروف — `400 bad_path`.
    if (!VideoMedia.looksLikeStoragePath(path)) return null;
    if (_isLegacyChatPath(path)) return _safe(() => _legacy.readUrl(path));
    MediaReadFailure? primaryError;
    try {
      final primary = await _primary.readUrl(path);
      if (primary != null) return primary;
    } on MediaReadFailure catch (error) {
      // مش بنبلعه: لو المسار القديم كمان مالوش نتيجة، السبب ده هو اللي
      // بيتسجّل مع الصورة.
      primaryError = error;
    } catch (_) {
      primaryError = const MediaReadFailure('read_url_unknown');
    }
    // **الاحتياطي بيتجرّب على «مش موجود» بس.**
    //
    // قبل كده كان بيتجرّب على أي فشل: 401 (جلسة باطلة)، 403، مهلة، شبكة
    // قطعت — كلهم كانوا بيضربوا طلب تاني على `storage/v1/object/sign/
    // chat-media/...` بيرجّع 400 `NoSuchKey` دايمًا بعد التحويل لـB2.
    // يعني طلبين وخطأين لسبب واحد، والخطأ التاني كان بيغطّي السبب الحقيقي.
    //
    // الباكت القديم ماله معنى غير للملفات اللي اترفعت قبل التحويل، ودول
    // B2 بيرجّع لهم `no_such_key`/404. الحالات التانية ليها مساراتها
    // (401 → `sessionExpired`، شبكة → إعادة محاولة) — والاحتياطي مش هيساعد
    // فيها.
    //
    // **مؤقت بطبيعته:** الملف القديم بيتحمّل مرة وبيدخل الكاش. لما الملفات
    // القديمة تتنقل أو تخلص، السطر ده (و`SupabaseMediaStorage`) يتشالوا.
    if (primaryError != null &&
        classifyMediaFailure(primaryError.reason) != MediaFailureKind.missing) {
      throw primaryError;
    }
    // محاولة واحدة بس لكل مسار: لو الاحتياطي فشل كمان، خلاص — مفيش لوب.
    if (!_legacyTried.add(path)) {
      if (primaryError != null) throw primaryError;
      return null;
    }
    if (_legacyTried.length > 500) _legacyTried.clear();
    // الدالة ممكن ترمي (شبكة، 4xx، CORS) — قبل كده الاستثناء كان بيوقف
    // السطر اللي بعده، فالمسار القديم ماكانش بيتجرّب خالص.
    final legacy = await _safe(() => _legacy.readUrl(path));
    if (legacy != null) return legacy;
    if (primaryError != null) throw primaryError;
    return null;
  }

  Future<T?> _safe<T>(Future<T?> Function() call) async {
    try {
      return await call();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<int>?> download(String path) async {
    if (!VideoMedia.looksLikeStoragePath(path)) return null;
    if (_isLegacyChatPath(path)) return _safe(() => _legacy.download(path));
    MediaReadFailure? primaryError;
    try {
      final primary = await _primary.download(path);
      if (primary != null) return primary;
    } on MediaReadFailure catch (error) {
      // السبب بيتحفظ، والبحث بيكمّل في الباكت القديم — الفشل بيطلع
      // للمستخدم بس لو كل المحاولات فشلت.
      primaryError = error;
    } catch (_) {
      // نفس قاعدة `readUrl`: أي خطأ مش معروف بيتسجّل بسبب عام، مش يتبلع.
      primaryError = const MediaReadFailure('read_url_unknown');
    }
    // **نفس قاعدة `readUrl`: الاحتياطي على «مش موجود» بس.**
    //
    // كان فيه هنا `catch` تاني بيفحص الشرط ده، بس `on MediaReadFailure`
    // فوق بيمسك الحالة الأول فماكانش بيتنفّذ أبدًا: 401 (جلسة باطلة) كان
    // بينزل يجرب سوبابيز ويرجّع بايتات لو لقى الملف هناك، بدل ما يطلع
    // `sessionExpired` للمستخدم. الفحص دلوقتي بعد الـcatchين، فبيشتغل فعلًا.
    if (primaryError != null &&
        classifyMediaFailure(primaryError.reason) != MediaFailureKind.missing) {
      throw primaryError;
    }
    if (!_legacyTried.add(path)) {
      if (primaryError != null) throw primaryError;
      return null;
    }
    if (_legacyTried.length > 500) _legacyTried.clear();
    final legacy = await _safe(() => _legacy.download(path));
    if (legacy != null) return legacy;
    if (primaryError != null) throw primaryError;
    return null;
  }

  @override
  Future<void> forgetSignedUrl(String path) async {
    // الكاش بتاع الطبقة اللي وقّعت اللينك — بنجرّب الاتنين لأن المسار
    // نفسه هو اللي بيحدد مين وقّعه.
    try {
      await _primary.forgetSignedUrl(path);
    } catch (_) {
      // الطبقة دي مابتكاشش
    }
    try {
      await _legacy.forgetSignedUrl(path);
    } catch (_) {
      // الطبقة دي مابتكاشش
    }
  }

  @override
  Future<void> delete(String path) async {
    if (_isLegacyChatPath(path)) {
      await _legacy.delete(path);
      return;
    }
    try {
      await _primary.delete(path);
    } catch (_) {
      // الملف ممكن يكون في سوبابيز (قديم) — بنكمّل
    }
    try {
      await _legacy.delete(path);
    } catch (_) {
      // اتمسح خلاص أو مش موجود هناك
    }
  }
}

/// المزوّد الشغال دلوقتي.
///
/// الرجوع لسوبابيز = تغيير السطر ده لـ `SupabaseMediaStorage()` (سطر واحد).
final MediaStorage activeMediaStorage = FallbackMediaStorage();
