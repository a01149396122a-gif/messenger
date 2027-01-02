import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'browser_cache.dart' as browser_cache;
import 'local_message_store.dart';
import 'media_storage.dart';
import 'media_url_cache.dart';
import 'sticker_import.dart';
import 'app_settings.dart';
import '../core/settings/app_settings_store.dart';

/// كاش الميديا على القرص: صور، صور مجموعات، فويس، وملفات.
///
/// ليه؟ قبل كده كل صورة كانت بتتنزّل من جديد: لينك موقّع كل مرة، والـ
/// Image cache بتاع فلاتر في الذاكرة بيضيع لما التطبيق يروح للخلفية.
/// يعني صورة شوفتها عشر مرات بتتنزّل عشر مرات.
///
/// القرارات:
/// - **المفتاح = مسار التخزين** جوه الباكت، مش اللينك الموقّع. اللينك
///   بيتغيّر كل ساعة، والمسار ثابت. أي صورة جديدة بتاخد مسار جديد
///   (فيه client_msg_id)، فمفيش خطر إن صورة قديمة تتخدم مكان جديدة.
/// - **مجلد لكل مستخدم**: `<appSupport>/media_cache/<uid>/`. نفس المستخدم
///   لما يرجع يلاقي كل حاجة زي ما هي، وحساب تاني على نفس الموبايل مش
///   قادر يوصل لملفات الأول من التطبيق.
/// - **مفيش فهرس JSON**: وقت آخر تعديل للملف هو وقت آخر استخدام، وحجمه
///   هو حجمه. الفهرس بيفضل صح مهما حصل، ومفيش ملف ممكن يبوظ.
/// - **الكتابة ذرّية**: ملف مؤقت + rename، عشان صورة نصها نازل ما تتحفظش.
/// - **سقف حجم + LRU**: 250 ميجا، وبننزل لـ 200 لما نعدّي.
/// مدخل كاش واحد: الملف ومعلوماته وقت الجمع.
///
/// الحجم ووقت التعديل بيتقراوا مرة واحدة مع بعض، عشان التنظيف يشتغل على
/// أرقام متسقة حتى لو ملف اتغير أو اتشال بعد الجمع.
class _CacheEntry {
  const _CacheEntry(this.file, this.modified, this.size);

  final File file;
  final DateTime modified;
  final int size;
}

class MediaCache {
  MediaCache._();

  static final MediaCache instance = MediaCache._();

  static const String bucket = 'chat-media';

  /// باكت الملصقات. الملصق بيتخزن فيه بمسار `<uid>/<pack_id>/<file>.webp`،
  /// وشيت الملصقات بيمرّر الباكت ده صريح. أي حد تاني (فقاعة الملصق في
  /// الشات مثلاً) مش عارف الباكت، فبنجرّب الاتنين بالترتيب.
  static const String stickerBucket = 'stickers';
  /// خطّاف للاختبارات بس: بدل ما نقرا من الكاش/الشبكة، بنسأل الدالة دي
  /// عن ملف محلي. الإنتاج مبيلمسهوش أبدًا (بيفضل null).
  static Future<File?> Function(String path, String? bucketId)? debugResolver;

  /// خطّاف للاختبارات بس: مجلد الكاش بدل مجلد التطبيق.
  static Directory? debugDir;

  /// خطّاف للاختبارات بس: مصدر البايتات بدل التخزين الشغال.
  static MediaStorage? debugStorage;

  /// سقف الكاش من الإعدادات (`media.cache_max_mb`، الافتراضي ٢٥٠ ميجا)،
  /// والتنظيف بينزل لحد ٨٠٪ منه — نفس نسبة ٢٥٠←٢٠٠ القديمة.
  static int get maxBytes => AppSettingsStore.instance.cacheMaxBytes;
  static int get trimToBytes => AppSettingsStore.instance.cacheTrimBytes;

  Directory? _dir;
  final Map<String, Future<File?>> _inFlight = <String, Future<File?>>{};

  /// كاشات في الرام بتتمسح مع كاش القرص ومع تسجيل الخروج.
  ///
  /// كاش لينك موقّع أو صورة على الـGPU مش ملك لملف واحد، فمفيش مكان طبيعي
  /// يمسحه. اللي بيملك الكاش بيسجّل دالة المسح بتاعته هنا، والمسح المركزي
  /// بينده عليهم كلهم — ده كمان خصوصية: جهاز مشترك مايفضلش فيه صور حد
  /// تاني بعد الخروج.
  static final List<void Function()> _memoryCaches = <void Function()>[];

  /// كاش لينكات باكت الملصقات (باكته مش خارج من `MediaStorage`).
  static final MediaUrlCache _stickerUrls =
      MediaUrlCache(storeId: 'stickers');

  static void registerMemoryCache(void Function() clear) {
    _memoryCaches.add(clear);
  }

  /// آخر سبب فشل لكل مسار — الواجهة بتعرضه بدل ما تسكت.
  ///
  /// الفشل نفسه لسه بيرجّع null (كل الشاشات متعوّدة على كده)، بس السبب
  /// بيتسجّل هنا عشان الفقاعة تقول «تعذّر التحميل — جرّب تاني» وتقدر
  /// تسجّله في اللوج بدل ما تفضل مربع فاضي بلا أثر.
  final Map<String, String> _failures = <String, String>{};

  /// سبب آخر فشل لمسار، أو null لو آخر محاولة نجحت.
  String? lastFailureFor(String path) => _failures[path];

  /// تسجيل سبب فشل جاي من برّه الكاش (زي فشل اللينك الموقّع على الويب).
  ///
  /// من غيرها كل فشل مش من مسار التنزيل كان بيتقرا «مجهول» في الفقاعة،
  /// وأهم حالة ضايعة: 401 `not_signed_in` = الجلسة خلصت.
  void recordFailure(String path, String reason) => _recordFailure(path, reason);

  /// مسح السبب المسجّل — «حاول تاني» لازم يمسحه، وإلا الفقاعة تفضل مكسورة.
  void clearFailure(String path) => _failures.remove(path);

  static String _reasonOf(Object error) {
    if (error is MediaReadFailure) return error.reason;
    final text = error.toString();
    return text.length > 160 ? text.substring(0, 160) : text;
  }

  Future<Directory> _ensureDir() async {
    final override = debugDir;
    if (override != null) {
      if (!await override.exists()) await override.create(recursive: true);
      return override;
    }
    final existing = _dir;
    if (existing != null && await existing.exists()) return existing;
    final base = await getApplicationSupportDirectory();
    final uid = LocalMessageStore.currentUser ?? 'anon';
    final dir = Directory('${base.path}/media_cache/$uid');
    if (!await dir.exists()) await dir.create(recursive: true);
    // من غير .nomedia، أندرويد بيفهرس الصور دي في معرض الجهاز — يعني صور
    // شات خاصة تظهر وسط صور الكاميرا.
    final marker = File('${base.path}/media_cache/.nomedia');
    try {
      if (!await marker.exists()) await marker.writeAsString('', flush: true);
    } catch (_) {
      // مش حرج
    }
    _dir = dir;
    return dir;
  }

  /// مفتاح الملف على القرص: بصمة (الباكت + المسار).
  ///
  /// الباكت جزء من المفتاح لأن نفس شكل المسار ممكن يتكرر في باكتين
  /// (`chat-media` و`stickers`)، وساعتها ملف مكان ملف من غير ما حد ياخد
  /// باله. لو الباكت مش معروف ([bucketId] فاضي) بنرجع للمفتاح القديم
  /// بالمسار بس، عشان الكاش الموجود على الأجهزة ما يتلغي دفعة واحدة.
  static String keyFor(String path, {String? bucketId}) {
    final seed = bucketId == null ? path : '$bucketId|$path';
    // utf8 مش codeUnits: codeUnits ترميز UTF-16، فأي مسار فيه حرف عربي
    // أو إيموجي كان بيدي بصمة مختلفة عن المسار اللي اترفع بيه.
    return sha256.convert(utf8.encode(seed)).toString();
  }

  /// مفتاح الملف على القرص للباكت الشغال.
  ///
  /// أي مسار بيستخدم الباكت الافتراضي لو مش محدد، والتنزيل بيكتب بنفس
  /// المفتاح ده بالظبط — أي اختلاف بينهم معناه cache miss في كل مرة.
  static String storageKeyFor(String path, String? bucketId) =>
      keyFor(path, bucketId: bucketId ?? bucket);

  /// المفتاح الوحيد لأي ملف على القرص.
  ///
  /// كل lookup/get/getStreamed/put و_inFlight بيمرّوا من هنا، والمفتاح
  /// دايمًا storageKeyFor(path, bucketId ?? bucket) — يعني نفس المسار بيدي
  /// نفس الملف مهما نادى اللي بيسأل من غير باكت. أي حساب مفتاح تاني في
  /// الملف ده (أو خارجه) معناه ملف بيتكتب بمفتاح وبيتدوّر بمفتاح تاني.
  String _keyFor(String path, String? bucketId) =>
      storageKeyFor(path, bucketId);

  Future<File> _fileFor(String path, String? bucketId) async {
    final dir = await _ensureDir();
    return File('${dir.path}/${_keyFor(path, bucketId)}.bin');
  }

  /// الملف لو موجود على القرص — من غير أي شبكة. بيحدّث وقت آخر استخدام.
  /// عدّادات تشخيص للاختبارات بس: كام نداء بحث، كام قراءة قرص فعلية،
  /// كام لمسة LRU (كتابة على الديسك)، وكام تنزيل شبكة.
  static int debugLookups = 0;
  static int debugDiskReads = 0;
  static int debugTouches = 0;
  static int debugDownloads = 0;

  static void debugReset() {
    debugLookups = 0;
    debugDiskReads = 0;
    debugTouches = 0;
    debugDownloads = 0;
  }

  /// ملفات اتأكدنا إنها على القرص في الجلسة دي: مفتاح التخزين ← الملف.
  ///
  /// كل `lookup` كان بيسأل القرص من الأول (exists + length +
  /// setLastModified = ٥ نداءات نظام وكتابة). في شات فيه صور، كل صورة
  /// بترجع للشاشة مع السكرول كانت بتعيد النداءات دي كلها — مع إن الملف
  /// ما اتغيّرش. الخريطة دي بتخلي أول بحث بس هو اللي يسأل القرص.
  final Map<String, File> _present = <String, File>{};

  /// آخر مرة لمست فيها ملف لـLRU، عشان ما نكتبش على الديسك مع كل بحث.
  final Map<String, DateTime> _touchedAt = <String, DateTime>{};

  /// أقل مدة بين لمسة وأختها لنفس الملف. دقة LRU بدقيقة مش محتاجة أكتر.
  static const Duration touchInterval =
      Duration(minutes: 10); // design-lint: ok (فاصل لمسة LRU، مش حركة)

  /// الملف لو معروف إنه على القرص — من غير أي IO.
  ///
  /// بيتستخدم لرسم أول إطار من غير ما نستنى Future: قبل كده كل رجوع
  /// لصورة في السكرول كان بيعرض هيكل التحميل لحين ما بحث القرص يخلص،
  /// والمستخدم بيشوفه «إعادة تحميل».
  File? cachedFileFor(String path, {String? bucketId}) {
    if (path.isEmpty || debugResolver != null) return null;
    return _present[_keyFor(path, bucketId)];
  }

  /// سقف خريطة «موجود في الرام»: مدخل لكل مسار اتشاف في الجلسة.
  ///
  /// المدخل نفسه صغير (مسار + File)، بس من غير سقف الخريطة بتكبر مع كل
  /// صورة في كل شات اتفتح لحد ما التطبيق يتقفل — نمو بلا نهاية في الرام
  /// على جهاز ضعيف. أول ما نعدّي السقف بنطرد أقدم مسار، واللي بيتطرد
  /// بيرجع للقرص في أول استخدام (ملف واحد، مش تنزيل).
  static const int maxPresentEntries = 600;

  void _trimPresent() {
    while (_present.length > maxPresentEntries) {
      final String oldest = _present.keys.first;
      _present.remove(oldest);
      _touchedAt.remove(oldest);
    }
  }

  /// عدد المسارات المحفوظة في الرام — للاختبارات بس.
  int get debugPresentCount => _present.length;

  /// بيمسح الملف من خريطة «موجود» (اتشال أو بقى مش صالح).
  void _forgetPresent(String key) {
    _present.remove(key);
    _touchedAt.remove(key);
  }

  /// لمسة LRU بحد أدنى بين اللمسات.
  void _touch(String key, File file, {bool force = false}) {
    final now = DateTime.now();
    final last = _touchedAt[key];
    if (!force && last != null && now.difference(last) < touchInterval) return;
    _touchedAt[key] = now;
    debugTouches++;
    unawaited(file.setLastModified(now).catchError((Object _) => file));
  }

  Future<File?> lookup(String path, {String? bucketId}) async {
    debugLookups++;
    if (path.isEmpty) return null;
    final override = debugResolver;
    if (override != null) return override(path, bucketId);
    final key = _keyFor(path, bucketId);
    // اتأكدنا منه قبل كده في الجلسة دي: مفيش أي IO.
    final known = _present[key];
    if (known != null) {
      _touch(key, known);
      return known;
    }
    debugDiskReads++;
    try {
      final file = await _fileFor(path, bucketId);
      if (!await file.exists()) return null;
      final length = await file.length();
      if (length == 0) {
        // ملف فاضي = كتابة اتقطعت قبل كده
        await file.delete();
        return null;
      }
      // ملف WebP تالف (نص تنزيل، صفحة خطأ اتخزنت، ترميز مكسور) مش بيتعرض
      // ولا بيفضل في الكاش للأبد: بنمسحه عشان المحاولة الجاية تنزّله تاني.
      if (path.toLowerCase().endsWith('.webp') &&
          !await _isValidWebpFile(file)) {
        try {
          await file.delete();
        } catch (_) {
          // اتمسح في نفس اللحظة
        }
        return null;
      }
      _present[key] = file;
      _trimPresent();
      _touch(key, file, force: true);
      return file;
    } catch (_) {
      return null;
    }
  }

  /// الملف من الكاش، أو تنزيل مرة واحدة بس.
  ///
  /// التنزيلات المتزامنة لنفس المسار بتتجمّع في نفس الـ future: قايمة
  /// فيها 20 صورة لنفس المجموعة ما بتعملش 20 طلب لنفس الصورة.
  /// بيمسح ملف واحد من الكاش (صورة تالفة اتقرأت وفشل فكّها).
  ///
  /// من غير كده الملف التالف بيفضل يترجّع من `lookup` في كل مرة، والفشل
  /// بيتكرر للأبد رغم إن التنزيل الجديد كان هينجح.
  Future<void> evict(String path, {String? bucketId}) async {
    _forgetPresent(_keyFor(path, bucketId));
    try {
      final file = await _fileFor(path, bucketId);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // مفيش ملف أصلًا
    }
    _failures.remove(path);
  }

  /// بيسجّل سبب أول فشل في الدورة الحالية.
  ///
  /// بعد ما باكت المحادثات يفشل بـ500، محاولة باكت الملصقات بترجّع 404 —
  /// لو كتبت فوقه السبب الحقيقي بيضيع. أول سبب هو اللي بيتقال للمستخدم.
  void _recordFailure(String path, String reason) {
    _failures.putIfAbsent(path, () => reason);
  }

  Future<File?> get(String path, {String? bucketId}) async {
    if (path.isEmpty) return null;
    final cached = await lookup(path, bucketId: bucketId);
    if (cached != null) return cached;
    return _fetch(path, bucketId);
  }

  /// نفس [get] بس بيرجّع البايتات جاهزة.
  ///
  /// الإشعارات بتحتاج bytes مش مسار ملف، و`notification_service` لازم يفضل
  /// ويب-آمن (مفيش `dart:io` فيه)، فالتعامل مع الملف بيتقفل هنا.
  Future<Uint8List?> bytesFor(String path, {String? bucketId}) async {
    final File? file = await get(path, bucketId: bucketId);
    if (file == null) return null;
    try {
      final Uint8List bytes = await file.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  /// التنزيل نفسه (من غير بحث): بحث واحد قبلها كفاية.
  ///
  /// [getWithSource] كانت بتعمل بحثين على التوالي (واحد فيها وواحد جوه
  /// [get])، وكل بحث على القرص ٥ نداءات نظام.
  Future<File?> _fetch(String path, String? bucketId) async {
    final key = _keyFor(path, bucketId);
    final existing = _inFlight[key];
    if (existing != null) return existing;
    // دورة تنزيل جديدة فعلًا: السبب القديم بيتشال هنا بس. لو فيه تنزيل
    // شغّال بالفعل، اللي جاي بيستناه ومش من حقه يمسح سببه.
    _failures.remove(path);

    final future = _download(path, bucketId);
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(key);
    }
  }

  /// زي [get] بالظبط، بس بتقول كمان إذا كان الملف جه من الشبكة في النداء
  /// ده (`fromNetwork: true`) ولا كان موجود على الجهاز (`false`).
  ///
  /// الصور بتستخدمها عشان تعمل fade للصور الجاية من الشبكة بس: صورة
  /// موجودة على الديسك لازم تظهر فورًا، حتى لو الـRAM ImageCache كان
  /// طردها أثناء سكرول سريع (`wasSynchronouslyLoaded` بترجع false في
  /// الحالة دي وبتعمل وميض).
  Future<({File? file, bool fromNetwork})> getWithSource(
    String path, {
    String? bucketId,
  }) async {
    if (path.isEmpty) return (file: null, fromNetwork: false);
    final cached = await lookup(path, bucketId: bucketId);
    if (cached != null) return (file: cached, fromNetwork: false);
    final file = await _fetch(path, bucketId);
    return (file: file, fromNetwork: file != null);
  }

  /// الملف من الكاش، أو تنزيل بتيار للفيديوهات الكبيرة.
  ///
  /// [get] بيقرا الملف كله في الذاكرة (بايتس) — ده تمام لصورة، ومش تمام
  /// لفيديو ٥٠ ميجا على جهاز بذاكرة صغيرة. هنا البايتات بتروح على ملف
  /// مؤقت وبعدين rename، فالكاش بيفضل ذرّي وبنفس المفاتيح والتنظيف.
  Future<File?> getStreamed(
    String path, {
    String? bucketId,
    void Function(double progress)? onProgress,
  }) async {
    if (path.isEmpty) return null;
    // نفس الباكت اللي التنزيل بيكتب بيه: قبل كده الـlookup كان بيدوّر
    // بمفتاح من غير الباكت والتنزيل بيكتب بمفتاح فيه الباكت، فالملف
    // كان بيتنزّل من الأول كل مرة تفتح فيها فيديو.
    final effective = bucketId ?? bucket;
    final cached = await lookup(path, bucketId: effective);
    if (cached != null) return cached;

    // نفس مفتاح [get] بالظبط: الباكت جزء من المفتاح (وإلا تنزيلين لنفس
    // المسار من باكتين يتجمّعوا في future واحد)، والحساب من مكان واحد.
    // المفتاح بالباكت الفعّال: قبل كده كان بيتحسب من `bucketId` الخام
    // (غالبًا null) بينما الكتابة بتحصل بمفتاح فيه الباكت — فنفس الملف
    // كان بيتنزّل مرتين في نفس اللحظة.
    final key = _keyFor(path, effective);
    final existing = _inFlight[key];
    if (existing != null) return existing;
    _failures.remove(path);

    final future = _downloadStreamed(path, effective, onProgress);
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(key);
    }
  }

  /// عميل HTTP واحد لكل التنزيلات.
  ///
  /// قبل كده كان كل صورة بتفتح HttpClient جديد = مصافحة TLS جديدة
  /// (مئات المللي ثانية على الموبايل) لكل صورة في الشات. العميل الواحد
  /// بيعيد استخدام الاتصال والـTLS session.
  static final HttpClient _sharedHttp = HttpClient()
    // من غير مهلة اتصال، فتح الاتصال على شبكة ميتة يقعد مفتوح من غير
    // نهاية: مهلة السكون تحت بتحمي القراءة بس، مش لحظة الاتصال نفسها.
    ..connectionTimeout = const Duration(seconds: 20); // design-lint: ok (مهلة شبكة، مش حركة)

  /// رقم الدورة الحالية للكاش: بيتزوّد مع كل مسح أو تبديل حساب.
  ///
  /// التنزيل الشغّال مش بيتلغى لما الكاش يتمسح، و`_ensureDir()` بعد المسح
  /// بيعمل مجلد الحساب الجديد — فملف الحساب القديم كان بيتكتب جوه مجلد
  /// الحساب الجديد. الكتابة بتتحقق من الرقم قبل الـrename.
  int _epoch = 0;

  /// مسار مؤقت فريد لكل عملية.
  ///
  /// `${file.path}.tmp` الثابت كان معناه إن `put` و`_downloadOnce` و
  /// `_downloadStreamed` بيكتبوا على نفس الملف في نفس اللحظة لو اشتغلوا
  /// على نفس المسار.
  static int _tmpSeq = 0;

  String _tmpPath(File target) =>
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}_${_tmpSeq++}.tmp';

  /// أقصى سكوت بين جزء وجزء في التنزيل.
  ///
  /// التنزيل الكبير على شبكة بتتنقل بيسكت من غير ما يقفل ولا يكمل: من غير
  /// الحد ده الصورة/الفيديو بيفضلوا «بيتنزّلوا» للأبد والـ in-flight ما
  /// بيتفكّش أبدًا.
  static const Duration downloadStallTimeout = Duration(seconds: 45); // design-lint: ok (مهلة شبكة، مش حركة)

  /// مسار الملف الناقص: ثابت للمسار الواحد عشان التنزيل يكمّل من مكانه.
  ///
  /// [_tmpPath] الفريد كان معناه إن كل محاولة بتبدأ ملف جديد، فالاتصال لما
  /// يقطع في النص الميجابايت اللي نزلت بتضيع والمستخدم يبدأ من الأول.
  static File _partFor(File target) => File('${target.path}.part');

  /// جزء ناقص قديم (تنزيل اتساب أسبوع) مش هيستخدمه حد: بيتشال عشان ما
  /// يفضلش ياكل من مساحة الكاش للأبد.
  static const Duration partialMaxAge = Duration(days: 7); // design-lint: ok (عمر ملف ناقص، مش حركة)

  Future<File?> _downloadStreamed(
    String path,
    String bucketId,
    void Function(double progress)? onProgress,
  ) async {
    // محاولتين زي الصور: ٤٠٣ معناه اللينك مات، مش إن مفيش صلاحية.
    // وفشل الشبكة في النص بياخد المحاولة التانية كمان (مش صفر).
    final int epoch = _epoch;
    for (var attempt = 0; attempt < 2; attempt++) {
      final client = _sharedHttp;
      File? part;
      try {
        // مفيش سقف على الـhandshake لوحده: طلب اللينك الموقّع ممكن يقعد
        // معلّق، والـconnectionTimeout مش بيغطيه.
        final url = await _signedUrl(path, bucketId)
            .timeout(const Duration(seconds: 20)); // design-lint: ok (مهلة شبكة، مش حركة)
        if (url == null || url.isEmpty) {
          // من غير اللينك مفيش تنزيل، والمحاولة التانية ممكن تنجح لو
          // المشكلة كانت في الطلب نفسه. السبب بيتسجّل عشان الفقاعة تقوله.
          _recordFailure(path, 'signed_url_unavailable');
          continue;
        }
        final file = await _fileFor(path, bucketId);
        part = _partFor(file);

        // كم بايت عندنا خلاص؟ الاتصال اللي قطع في النص بيسيب الجزء ده،
        // والطلب الجاي بيكمّل منه بدل ما يبدأ من الصفر.
        int have = 0;
        if (await part.exists()) {
          final int age = DateTime.now().difference(
            (await part.stat()).modified,
          ).inHours;
          if (age > partialMaxAge.inHours) {
            try {
              await part.delete();
            } catch (_) {
              // اتمسح خلاص
            }
          } else {
            have = await part.length();
          }
        }

        final request = await client
            .getUrl(Uri.parse(url))
            .timeout(const Duration(seconds: 20)); // design-lint: ok (مهلة شبكة، مش حركة)
        if (have > 0) {
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
        }
        final response = await request.close()
            .timeout(const Duration(seconds: 20)); // design-lint: ok (مهلة شبكة، مش حركة)

        // ٤١٦: النطاق المطلوب مش موجود (الملف اتغيّر أو الجزء بقى أكبر
        // منه). بنمسح الجزء ونبدأ من الأول في المحاولة الجاية.
        if (response.statusCode == HttpStatus.requestedRangeNotSatisfiable) {
          await response.drain<void>();
          try {
            if (await part.exists()) await part.delete();
          } catch (_) {
            // اتمسح خلاص
          }
          _recordFailure(path, 'range_not_satisfiable');
          continue;
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.drain<void>();
          _recordFailure(path, 'http_${response.statusCode}');
          // ٤٠٣/٤٠٤: اللينك المحفوظ مش مقبول — فات معاده قبل ما ساعة
          // الجهاز تحس، أو الحالة/الرسالة اللي كانت بتسمح بالقراءة
          // اتشالت. بيتشال من الكاش عشان المحاولة التانية توقّع لينك
          // جديد بدل ما تعيد نفس الميت.
          if (response.statusCode == 403 || response.statusCode == 404) {
            if (bucketId == stickerBucket) {
              _stickerUrls.remove(path, bucketId: bucketId);
            } else {
              // اللينك بيتشال من كاش طبقة التخزين نفسها، عشان المحاولة
              // التانية توقّع واحد جديد.
              await (debugStorage ?? activeMediaStorage)
                  .forgetSignedUrl(path);
            }
          }
          continue;
        }

        // السيرفر كمّل من مكانه (206) ولا بعت الملف كله من الأول (200)؟
        // 200 مع وجود جزء معناه إن السيرفر مابيدعمش النطاقات: بنكتب من
        // الأول وإلا الملف بيطلع بايتات مكررة.
        final bool resumed =
            have > 0 && response.statusCode == HttpStatus.partialContent;
        if (!resumed && have > 0) {
          have = 0;
          try {
            if (await part.exists()) await part.delete();
          } catch (_) {
            // اتمسح خلاص
          }
        }

        final sink = part.openWrite(
          mode: resumed ? FileMode.append : FileMode.write,
        );
        // الطول الكلي: مع النطاق، الهيدر هو طول الباقي بس.
        final int bodyLength = response.contentLength;
        final int total = bodyLength > 0 ? have + bodyLength : -1;
        try {
          // بدل pipe: بنعدّ البايتات اللي بتوصل عشان التنزيل اليدوي يعرض
          // نسبة حقيقية مش سبينر. contentLength هو طول الملف المضغوط لو
          // فيه gzip، والنسبة تقريبية ساعتها — كفاية للمستخدم.
          var received = have;
          if (onProgress != null && total > 0) {
            onProgress((received / total).clamp(0.0, 1.0));
          }
          await for (final List<int> chunk
              in response.timeout(downloadStallTimeout)) {
            sink.add(chunk);
            received += chunk.length;
            if (onProgress != null && total > 0) {
              onProgress((received / total).clamp(0.0, 1.0));
            }
          }
        } finally {
          // pipe بيقفل الـsink لما الستريم يخلص، لكن لو الاتصال قطع في
          // النص أو المهلة ضربت الملف ممكن يفضل مفتوح والمسح بعد كده يفشل.
          try {
            await sink.close();
          } catch (_) {
            // اتقفل خلاص
          }
        }

        final length = await part.exists() ? await part.length() : 0;
        // الحجم اللي السيرفر قاله هو الحكم: ملف ناقص (الاتصال قطع في النص
        // والسيرفر قفل الستريم بهدوء) كان بيتحفظ في الكاش ويتعرض تالف
        // للأبد. بنمسحه ونحاول تاني بدل ما نسلم ملف ناقص.
        // مع gzip الطول اللي في الهيدر هو المضغوط، والملف اللي بنكتبه هو
        // المفكوك — المقارنة بيه كانت بتطلع short_read على ملف سليم.
        final bool encoded = response.headers.value('content-encoding') != null;
        final int expected = encoded || total <= 0 ? -1 : total;
        if (length == 0 || (expected >= 0 && length != expected)) {
          _recordFailure(path, 'short_read');
          // ملف أقصر من اللي السيرفر قاله = تنزيل اتقطع، والبايتات اللي
          // وصلت سليمة: بنسيبها عشان المحاولة الجاية تكمّل منها. الملف
          // النهائي مش بيتكتب غير لما الطول يطابق، فمفيش خطر ملف ناقص في
          // الكاش. الأطول من المتوقع (أو صفر) مش قابل للاستكمال: بيتشال.
          if (length == 0 || (expected >= 0 && length > expected)) {
            try {
              if (await part.exists()) await part.delete();
            } catch (_) {
              // اتمسح خلاص
            }
          }
          continue;
        }
        if (epoch != _epoch) {
          try {
            if (await part.exists()) await part.delete();
          } catch (_) {
            // اتمسح خلاص
          }
          return null;
        }
        await part.rename(file.path);
        _present[_keyFor(path, bucketId)] = file;
        // سقف الرام: `lookup` بينده `_trimPresent`، لكن مسارات التنزيل
        // كانت بتضيف من غير سقف — فتح شات فيه ألف صورة كان بيكبّر
        // الخريطة بلا نهاية في الرام.
        _trimPresent();
        // عدّاد استهلاك الشبكة اللي بيتعرض في الإعدادات
        try {
          unawaited(AppSettings.instance.addNetworkBytes(await file.length()));
        } catch (_) {
          // العدّاد مش حرج
        }
        _failures.remove(path);
        unawaited(_evictIfNeeded());
        return file;
      } catch (error) {
        _recordFailure(path, _reasonOf(error));
        // فشل شبكة (أو وقفة): الجزء اللي نزل **بيفضل** عشان المحاولة
        // الجاية تكمّل منه. قبل كده كان بيتمسح، فكل قطع نت معناه من الأول.
        continue;
      }
    }
    return null;
  }

  Future<File?> _download(String path, String? bucketId) async {
    // محاولتين: اللينك الموقّع بيموت بعد 15 دقيقة، والـ 403 معناه
    // "اطلب لينك جديد" مش "المستخدم مش عنده صلاحية". المحاولة التانية
    // بتجيب لينك جديد بدل ما نعرض خطأ.
    //
    // من غير باكت صريح: بندوّر في باكت المحادثات الأول، وبعدين باكت
    // الملصقات مرة واحدة. المسار نفسه هو المفتاح، فملف واحد بيتنزّل مرة.
    final candidates = bucketId == null
        ? const <String>[bucket, stickerBucket]
        : <String>[bucketId];
    for (var index = 0; index < candidates.length; index++) {
      final name = candidates[index];
      // مسار المحادثات (أول مرشّح) بياخد محاولتين زي ما فوق؛ البحث في
      // باكت الملصقات محاولة واحدة، عشان ملصق مش موجود ما يضربش الشبكة
      // مرتين على الفاضي.
      final attempts = bucketId != null || index == 0 ? 2 : 1;
      for (var attempt = 0; attempt < attempts; attempt++) {
        // الملف بيتكتب بمفتاح اللي سأل، مش بمفتاح الباكت اللي التنزيل
        // جابه منه: قبل كده النداء من غير باكت كان بيتنزّل بمفتاح
        // «chat-media|path» والبحث بعد كده بيدوّر بمفتاح «path»، فالصورة
        // كانت بتتنزّل من الأول كل مرة التطبيق يتفتح.
        final file = await _downloadOnce(path, name, storeAsBucket: bucketId);
        if (file != null) return file;
      }
    }
    return null;
  }

  /// بيحفظ ملف موجود على الجهاز في الكاش تحت مسار التخزين.
  ///
  /// صورتك اللي بعتها موجودة عندك أصلًا؛ من غير النسخة دي الفقاعة
  /// بتنزّلها من السيرفر من الأول، ولو التنزيل فشل تفضل مربع فاضي.
  /// الملف بيتنسخ (مش بيتنقل): المصدر ملك الطابور/المستخدم.
  Future<File?> put(String path, File source, {String? bucketId}) async {
    if (path.isEmpty) return null;
    final int epoch = _epoch;
    try {
      if (!await source.exists()) return null;
      final file = await _fileFor(path, bucketId);
      final tmp = File(_tmpPath(file));
      await source.copy(tmp.path);
      if (epoch != _epoch) {
        try {
          if (await tmp.exists()) await tmp.delete();
        } catch (_) {
          // اتمسح خلاص
        }
        return null;
      }
      await tmp.rename(file.path);
      _present[_keyFor(path, bucketId)] = file;
      _trimPresent();
      _failures.remove(path);
      unawaited(_evictIfNeeded());
      return file;
    } catch (_) {
      return null;
    }
  }

  /// أول ٣٠ بايت بس من الملف على القرص: هيدر WebP كفاية للحكم.
  Future<bool> _isValidWebpFile(File file) async {
    RandomAccessFile? handle;
    try {
      handle = await file.open();
      if (await handle.length() < 30) return false;
      return parseWebpHeader(await handle.read(30)) != null;
    } catch (_) {
      return false;
    } finally {
      try {
        await handle?.close();
      } catch (_) {
        // مقفول خلاص
      }
    }
  }

  /// مصدر البايتات لمسار.
  ///
  /// مرفقات المحادثات بقت على B2 (الرفع والقراءة)، وقراءتها بتمشي على
  /// [activeMediaStorage] — اللي بيرجع لباكت سوبابيز لوحده للمسارات القديمة.
  /// باكت الملصقات مش جزء من واجهة التخزين دي: ليه باكت سوبابيز ثابت بيمرّره
  /// شيت الملصقات، فبيفضل على SDK سوبابيز زي ما كان.
  Future<List<int>?> _fetchBytes(String path, String bucketId) async {
    final override = debugStorage;
    if (override != null) return override.download(path);
    if (bucketId == stickerBucket) {
      return await Supabase.instance.client.storage
          .from(bucketId)
          .download(path);
    }
    return await (debugStorage ?? activeMediaStorage).download(path);
  }

  /// لينك قراءة مؤقت (15 دقيقة) من نفس المصدر.
  ///
  /// باكت الملصقات مش خارج من `MediaStorage` (بيمرّ على SDK سوبابيز
  /// مباشرة)، فكاشه هنا. مسارات المحادثات بتتكاش جوّه
  /// `MediaStorage.readUrl` بنفسها بمفتاح المسار.
  Future<String?> _signedUrl(String path, String bucketId) async {
    if (bucketId == stickerBucket) {
      final MediaUrlCache cache = _stickerUrls;
      await cache.ensureRestored();
      final DateTime now = DateTime.now();
      final CachedSignedUrl? cached =
          cache.lookup(path, bucketId: bucketId, now: now);
      if (cached != null) return cached.url;
      final url = await Supabase.instance.client.storage
          .from(bucketId)
          .createSignedUrl(path, 900);
      if (url.isNotEmpty) {
        cache.store(
          path,
          url: url,
          provider: 'supabase',
          // نفس عمر اللينك اللي طلبناه فوق.
          expiresAt: now.add(
            const Duration(seconds: 900), // design-lint: ok (عمر لينك، مش حركة)
          ),
          now: now,
          bucketId: bucketId,
        );
      }
      return url;
    }
    final media = await (debugStorage ?? activeMediaStorage).readUrl(path);
    return media?.url;
  }

  /// [storeAsBucket] هو الباكت اللي اللي سأل حدّده (مش باكت اللوب): الملف
  /// لازم يتكتب بنفس المفتاح اللي lookup بيدوّر بيه، وإلا الكاش ما بيصيبش
  /// أبدًا وكل صورة بتتنزّل من الأول كل مرة.
  Future<File?> _downloadOnce(String path, String bucketId,
      {required String? storeAsBucket}) async {
    // العصر بيتقرا قبل أي await: قراءته بعد التنزيل بتقارن القيمة الجديدة
    // بنفسها لو الكاش اتمسح في النص، فالملف القديم بيتكتب في الجلسة الجديدة.
    final int epoch = _epoch;
    debugDownloads++;
    try {
      final bytes = await _fetchBytes(path, bucketId);
      // مفيش بايتات = مفيش ملف: التخزين بيرجّع null لو المسار مش موجود،
      // والكتابة من غير الفحص ده بترمي على قيمة null.
      if (bytes == null) {
        // فشل من غير استثناء: من غير السطر ده _failures بيفضل شايل سبب
        // قديم للمسار، والفقاعة بتقول سبب مش هو اللي حصل دلوقتي.
        _recordFailure(path, 'not_found');
        return null;
      }
      final data = Uint8List.fromList(bytes);
      // نفس الفحص على اللي جاي من الشبكة: الملف التالف مبيتحفظش أصلاً.
      if (path.toLowerCase().endsWith('.webp') &&
          parseWebpHeader(data) == null) {
        _recordFailure(path, 'corrupt_webp');
        return null;
      }
      final file = await _fileFor(path, storeAsBucket);
      final tmp = File(_tmpPath(file));
      await tmp.writeAsBytes(data, flush: true);
      if (epoch != _epoch) {
        // الكاش اتمسح أو الحساب اتغيّر والملف ده مش بتاع الجلسة دي.
        try {
          if (await tmp.exists()) await tmp.delete();
        } catch (_) {
          // اتمسح خلاص
        }
        return null;
      }
      await tmp.rename(file.path);
      _present[_keyFor(path, storeAsBucket)] = file;
      _trimPresent();
      _failures.remove(path);
      unawaited(AppSettings.instance.addNetworkBytes(data.length));
      unawaited(_evictIfNeeded());
      return file;
    } catch (error) {
      _recordFailure(path, _reasonOf(error));
      // شبكة أو صلاحيات: مش بنكسر الواجهة، بترجع null والمحاولة الجاية
      return null;
    }
  }

  /// كل ملفات الكاش: التنزيلات (.bin) والكتابات اللي اتقطعت (.tmp).
  ///
  /// الحساب والتنظيف لازم يمشوا على نفس المجموعة، وإلا الرقم اللي المستخدم
  /// شايفه في الإعدادات مش هو اللي بيتظبط، وملفات .tmp بتفضل تتزايد من
  /// غير ما حد يشوفها.
  Future<({
    List<_CacheEntry> bins,
    List<_CacheEntry> tmps,
    List<_CacheEntry> parts,
    int total,
  })> _collect() async {
    final dir = await _ensureDir();
    final bins = <_CacheEntry>[];
    final tmps = <_CacheEntry>[];
    final parts = <_CacheEntry>[];
    var total = 0;
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final path = entity.path;
      final isTmp = path.endsWith('.tmp');
      // الأجزاء الناقصة (`.part`) بتنزّل بايتات حقيقية على القرص، فلازم
      // تتعدّ في الحجم وتتنضّف — قبل كده كانت خارج المسح خالص.
      final isPart = path.endsWith('.part');
      if (!isTmp && !isPart && !path.endsWith('.bin')) continue;
      try {
        final stat = await entity.stat();
        total += stat.size;
        // وقت التعديل بيتقرا هنا مرة واحدة. قبل كده كان بيتقرا بـstatSync
        // جوه comparator الـsort، وأي ملف يتشال في نفس اللحظة كان بيرمي
        // هناك ويقطع التنظيف كله.
        (isTmp
                ? tmps
                : (isPart ? parts : bins))
            .add(_CacheEntry(entity, stat.modified, stat.size));
      } catch (_) {
        continue;
      }
    }
    return (bins: bins, tmps: tmps, parts: parts, total: total);
  }

  /// مسح شغّال دلوقتي، أو خلص.
  ///
  /// كل تنزيل بينادي [_evictIfNeeded]، والمسح بيلفّ على مجلد الكاش كله
  /// ويعمل stat لكل ملف (٢٥٠ ميجا = مئات الملفات). من غير التجمع ده، فتح
  /// شات فيه ٣٠ صورة كان بيعمل ٣٠ لفة كاملة على المجلد في نفس اللحظة.
  Future<void>? _evicting;

  /// كتابة حصلت والمسح شغّال: ملفها مش في لقطة المسح الحالية.
  bool _evictAgain = false;

  /// بينزّل الحجم الكلي ويشيل الأقدم استخدامًا، مرة واحدة في المرة.
  ///
  /// النداءات المتزامنة بتستنى المسح الشغّال بدل ما تفتح مسح جديد، ولو
  /// حصلت كتابة في نصه بيتعمل مسح تاني واحد بس بعد ما يخلص.
  Future<void> _evictIfNeeded() {
    final Future<void>? running = _evicting;
    if (running != null) {
      _evictAgain = true;
      return running;
    }
    final future = _evictLoop();
    _evicting = future;
    return future;
  }

  /// خطّاف للاختبارات: بيشغّل نفس المسح الدوري من غير ما نستنى تنزيل
  /// ناجح. الإنتاج بيعدّي من [_evictIfNeeded] بعد كل كتابة.
  @visibleForTesting
  Future<void> sweepNow() => _evictIfNeeded();

  Future<void> _evictLoop() async {
    try {
      for (var pass = 0; pass < 2; pass++) {
        _evictAgain = false;
        await _evictOnce();
        if (!_evictAgain) break;
      }
    } finally {
      _evicting = null;
      _evictAgain = false;
    }
  }

  /// بينزّل الحجم الكلي ويشيل الأقدم استخدامًا لحد ما ينزل تحت [trimToBytes].
  ///
  /// خطوتين: الأول بنشيل الكتابات الناقصة (.tmp) اللي فات عليها وقت كفاية
  /// إنها مش بتتكتب دلوقتي، وبعدين LRU على التنزيلات الكاملة.
  Future<void> _evictOnce() async {
    try {
      final snapshot = await _collect();
      var total = snapshot.total;
      final cutoff = DateTime.now().subtract(const Duration(minutes: 10)); // design-lint: ok (مؤقت أو مهلة، مش حركة)
      for (final tmp in snapshot.tmps) {
        if (tmp.modified.isAfter(cutoff)) continue;
        try {
          await tmp.file.delete();
          total -= tmp.size;
        } catch (_) {
          // اتمسح في نفس اللحظة
        }
      }
      // نفس الحكاية للأجزاء الناقصة: تنزيل اتساب أسبوع مش هيكمّل، وبيفضل
      // ياكل من مساحة الكاش للأبد. الحد هو نفسه اللي في [_downloadStreamed]
      // (٧ أيام)، فمفيش جزء بيتشال من هنا قبل ما فرصة استكماله تخلص.
      final DateTime partCutoff = DateTime.now().subtract(partialMaxAge);
      for (final part in snapshot.parts) {
        if (part.modified.isAfter(partCutoff)) continue;
        try {
          await part.file.delete();
          total -= part.size;
        } catch (_) {
          // اتمسح في نفس اللحظة
        }
      }
      if (total <= maxBytes) return;
      final files = snapshot.bins;
      // الترتيب على وقت التعديل المحفوظ من _collect، مش stat جديد لكل
      // ملف جوه الـcomparator.
      files.sort((a, b) => a.modified.compareTo(b.modified));
      for (final entry in files) {
        if (total <= trimToBytes) break;
        try {
          await entry.file.delete();
          total -= entry.size;
          _present.removeWhere((String _, File f) => f.path == entry.file.path);
        } catch (_) {
          // ملف اتشال في نفس اللحظة
        }
      }
    } catch (_) {
      // التنظيف مش حرج
    }
  }

  /// الحجم الحالي للكاش بالبايت (للعرض في الإعدادات).
  ///
  /// نفس مجموعة التنظيف بالحرف: اللي بيتحسب هو اللي بيتنضف.
  ///
  /// على الويب بنجمع كمان كاش المتصفح اللي الـservice worker بيملاه —
  /// هو الكاش الحقيقي هناك، ومن غيره الرقم المعروض أقل من اللي على
  /// الجهاز فعلًا.
  Future<int> sizeBytes() async {
    var local = 0;
    try {
      local = (await _collect()).total;
    } catch (_) {
      local = 0;
    }
    return local + await browser_cache.sizeBytes();
  }

  /// مسح كاش المستخدم الحالي بس (وكاش المتصفح على الويب).
  Future<void> clear() async {
    Directory? dir;
    try {
      dir = await _ensureDir();
    } catch (_) {
      // مفيش مجلد نحسبه: بنكمّل على الحالة في الرام.
    }
    await _clearDirAndState(dir);
  }

  /// بيمسح كاش حساب معيّن — حتى لو المؤشر المحلي بقى حساب تاني أو null.
  ///
  /// [clear] بيحسب المجلد من `LocalMessageStore.currentUser`، والخروج
  /// بيصفّر المؤشر ده قبل ما مسح ما بعد الخروج يوصل (app.dart بيصفّره مع
  /// حدث الخروج، وsignOut بترجع بعده) — فكان بيمسح `media_cache/anon`
  /// الفاضي ويسيب مجلد المستخدم اللي خارج على الجهاز. هنا المجلد بيتحسب
  /// من صاحب الخروج نفسه.
  Future<void> clearFor(String uid) async {
    Directory? dir;
    try {
      dir = await _dirForUid(uid);
    } catch (_) {
      // مسار مش متاح: بنكمّل على الحالة في الرام.
    }
    await _clearDirAndState(dir);
  }

  /// مجلد كاش حساب معيّن، من غير ما نغيّر [_dir] ولا نعمل المجلد.
  Future<Directory?> _dirForUid(String uid) async {
    final override = debugDir;
    if (override != null) return override;
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/media_cache/$uid');
  }

  Future<void> _clearDirAndState(Directory? dir) async {
    try {
      if (dir != null && await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // مفيش حاجة تتشال
    }
    _dir = null;
    _epoch++;
    _inFlight.clear();
    _failures.clear();
    _present.clear();
    _touchedAt.clear();
    clearMemoryCaches();
    // نفس الزرار بيمسح كاش الـservice worker كمان: الملفات القديمة
    // بتفضل على جهاز المستخدم لو مسحنا الكاش المحلي بس.
    await browser_cache.clear();
  }

  /// بيمسح كل الكاشات اللي في الرام (لينكات موقّعة، صور على الـGPU...).
  static void clearMemoryCaches() {
    // لينك القراءة الموقّع بيموت مع الجلسة: حساب تاني مش لازم يستخدم لينك
    // اتوقّع لحساب قبله، حتى لو اللينك نفسه لسه في وقته.
    MediaUrlCache.clearAll();
    for (final clear in List<void Function()>.of(_memoryCaches)) {
      try {
        clear();
      } catch (_) {
        // كاش واحد وقع مايوقفش الباقي
      }
    }
  }

  /// بيتنادى عند تغيير المستخدم: المجلد بيتغيّر مع الـ uid الجديد.
  void resetScope() {
    _dir = null;
    _epoch++;
    _inFlight.clear();
    _failures.clear();
    _present.clear();
    _touchedAt.clear();
    clearMemoryCaches();
  }
}
