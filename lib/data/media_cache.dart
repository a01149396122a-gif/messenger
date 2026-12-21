import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'media_storage.dart';
import 'local_message_store.dart';
import 'sticker_import.dart';
import 'app_settings.dart';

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

  static const int maxBytes = 250 * 1024 * 1024;
  static const int trimToBytes = 200 * 1024 * 1024;

  Directory? _dir;
  final Map<String, Future<File?>> _inFlight = <String, Future<File?>>{};

  Future<Directory> _ensureDir() async {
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
    return sha256.convert(seed.codeUnits).toString();
  }

  String _nameFor(String path, String? bucketId) =>
      '${keyFor(path, bucketId: bucketId)}.bin';

  Future<File> _fileFor(String path, String? bucketId) async {
    final dir = await _ensureDir();
    return File('${dir.path}/${_nameFor(path, bucketId)}');
  }

  /// الملف لو موجود على القرص — من غير أي شبكة. بيحدّث وقت آخر استخدام.
  ///
  /// الباكت مش معروف ([bucketId] فاضي): بنجرّب مفتاح الباكت الأساسي الأول —
  /// ده اللي التنزيل بيكتب بيه فعلًا — وبعده المفتاح القديم بالمسار بس،
  /// عشان كاش الأجهزة اللي اتكتب قبل ما الباكت يبقى جزء من المفتاح ما يضيعش.
  /// من غير الترتيب ده القراءة بمفتاح والكتابة بمفتاح تاني، والكاش عمره ما
  /// بيضرب فكل فتح صورة بينزّلها من الشبكة تاني.
  Future<File?> lookup(String path, {String? bucketId}) async {
    if (path.isEmpty) return null;
    final override = debugResolver;
    if (override != null) return override(path, bucketId);
    final keys = bucketId == null
        ? const <String?>[bucket, null]
        : <String?>[bucketId];
    for (final key in keys) {
      final file = await _lookupKey(path, key);
      if (file != null) return file;
    }
    return null;
  }

  Future<File?> _lookupKey(String path, String? bucketId) async {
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
      await file.setLastModified(DateTime.now());
      return file;
    } catch (_) {
      return null;
    }
  }

  /// الملف من الكاش، أو تنزيل مرة واحدة بس.
  ///
  /// التنزيلات المتزامنة لنفس المسار بتتجمّع في نفس الـ future: قايمة
  /// فيها 20 صورة لنفس المجموعة ما بتعملش 20 طلب لنفس الصورة.
  Future<File?> get(String path, {String? bucketId}) async {
    if (path.isEmpty) return null;
    final cached = await lookup(path, bucketId: bucketId);
    if (cached != null) return cached;

    final key = bucketId == null ? path : '$bucketId|$path';
    final existing = _inFlight[key];
    if (existing != null) return existing;

    final future = _download(path, bucketId);
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(key);
    }
  }

  /// المزوّد اللي بنقرا منه.
  ///
  /// هو نفس مزوّد الرفع ([activeMediaStorage] = B2): هوية المرفق هي المسار،
  /// والمكان اللي الملف بيترفع عليه هو نفسه اللي لازم يتقرا منه. القراءة من
  /// باكت سوبابيز مباشرة بعد التحويل معناها 404 لكل ميديا جديدة (والباكت
  /// القديم لسه بيتجرّب كاحتياطي جوه [FallbackMediaStorage]).
  /// الاختبارات بتستبدل الحقل ده بمزوّد وهمي.
  ///
  /// البناء متأجّل لحد أول قراءة: مزوّد B2 بيمسك عميل سوبابيز في مُنشئه،
  /// وده مش موجود في اختبار وحدة عادي.
  static MediaStorage? _storage;
  static MediaStorage get storage => _storage ??= activeMediaStorage;
  static set storage(MediaStorage provider) => _storage = provider;

  /// يرجّع المزوّد الافتراضي — للاختبارات بعد ما تستبدله.
  static void resetStorage() => _storage = null;

  /// لينك قراءة للمسار: B2 الأول (عن طريق `media-read-url`)، وبعده سوبابيز
  /// (`createSignedUrl`).
  ///
  /// الباكت الوحيد اللي لسه على سوبابيز هو باكت الملصقات. كل مرفقات
  /// المحادثات (وصور البروفايل) بقت على B2، فأي قراءة بتمر من هنا.
  Future<MediaUrl?> _mint(String path, String bucketId) async {
    if (bucketId == MediaCache.bucket) {
      try {
        final media = await storage.readUrl(path);
        if (media != null) return media;
      } catch (_) {
        // شبكة أو صلاحية: بنجرّب الباكت القديم تحت بدل ما نرجّع فاضي.
      }
    }
    try {
      final signed = await Supabase.instance.client.storage
          .from(bucketId)
          .createSignedUrl(path, 900);
      if (signed.isEmpty) return null;
      return MediaUrl(
        url: signed,
        provider: 'supabase',
        expiresAt: DateTime.now().add(const Duration(minutes: 15)),
      );
    } catch (_) {
      return null;
    }
  }

  /// الملف من الكاش، أو تنزيل بتيار للفيديوهات الكبيرة.
  ///
  /// [get] بيقرا الملف كله في الذاكرة (بايتس) — ده تمام لصورة، ومش تمام
  /// لفيديو ٥٠ ميجا على جهاز بذاكرة صغيرة. هنا البايتات بتروح على ملف
  /// مؤقت وبعدين rename، فالكاش بيفضل ذرّي وبنفس المفاتيح والتنظيف.
  Future<File?> getStreamed(String path, {String? bucketId}) async {
    if (path.isEmpty) return null;
    final cached = await lookup(path, bucketId: bucketId);
    if (cached != null) return cached;

    final existing = _inFlight[path];
    if (existing != null) return existing;

    final future = _downloadStreamed(path, bucketId ?? bucket);
    _inFlight[path] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(path);
    }
  }

  Future<File?> _downloadStreamed(String path, String bucketId) async {
    final file = await _fileFor(path, bucketId);
    // محاولتين: اللينك بيموت بعد 15 دقيقة، والـ401/403 معناه «اطلب لينك
    // جديد» مش «مفيش صلاحية». كل محاولة بتاخد لينك طازة من [_mint].
    for (var attempt = 0; attempt < 2; attempt++) {
      final media = await _mint(path, bucketId);
      if (media == null) return null;
      final client = HttpClient();
      File? tmp;
      try {
        final request = await client.getUrl(Uri.parse(media.url));
        final response = await request.close();
        if (response.statusCode == 401 || response.statusCode == 403) {
          // اللينك مات — محاولة تانية بلينك جديد
          await response.drain<void>();
          continue;
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.drain<void>();
          return null;
        }
        tmp = File('${file.path}.tmp');
        final sink = tmp.openWrite();
        await response.pipe(sink);

        if (!await tmp.exists() || await tmp.length() == 0) {
          try {
            if (await tmp.exists()) await tmp.delete();
          } catch (_) {
            // اتمسح خلاص
          }
          continue;
        }
        await tmp.rename(file.path);
        // عدّاد استهلاك الشبكة اللي بيتعرض في الإعدادات
        try {
          unawaited(AppSettings.instance.addNetworkBytes(await file.length()));
        } catch (_) {
          // العدّاد مش حرج
        }
        unawaited(_evictIfNeeded());
        return file;
      } catch (_) {
        try {
          if (tmp != null && await tmp.exists()) await tmp.delete();
        } catch (_) {
          // اتمسح خلاص
        }
        return null;
      } finally {
        client.close();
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
    for (final name in candidates) {
      for (var attempt = 0; attempt < 2; attempt++) {
        final file = await _downloadOnce(path, name);
        if (file != null) return file;
      }
    }
    return null;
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

  Future<File?> _downloadOnce(String path, String bucketId) async {
    try {
      final media = await _mint(path, bucketId);
      if (media == null) return null;
      final client = HttpClient();
      try {
        final request = await client.getUrl(Uri.parse(media.url));
        final response = await request.close();
        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.drain<void>();
          return null;
        }
        final raw = await response.fold<List<int>>(
          <int>[],
          (acc, chunk) => acc..addAll(chunk),
        );
        if (raw.isEmpty) return null;
        final bytes = Uint8List.fromList(raw);
        // نفس الفحص على اللي جاي من الشبكة: الملف التالف مبيتحفظش أصلاً.
        if (path.toLowerCase().endsWith('.webp') &&
            parseWebpHeader(bytes) == null) {
          return null;
        }
        final file = await _fileFor(path, bucketId);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsBytes(bytes, flush: true);
        await tmp.rename(file.path);
        unawaited(AppSettings.instance.addNetworkBytes(bytes.length));
        unawaited(_evictIfNeeded());
        return file;
      } finally {
        client.close();
      }
    } catch (_) {
      // شبكة أو صلاحيات: مش بنكسر الواجهة، بترجع null والمحاولة الجاية
      return null;
    }
  }

  /// كل ملفات الكاش: التنزيلات (.bin) والكتابات اللي اتقطعت (.tmp).
  ///
  /// الحساب والتنظيف لازم يمشوا على نفس المجموعة، وإلا الرقم اللي المستخدم
  /// شايفه في الإعدادات مش هو اللي بيتظبط، وملفات .tmp بتفضل تتزايد من
  /// غير ما حد يشوفها.
  Future<({List<File> bins, List<File> tmps, int total})> _collect() async {
    final dir = await _ensureDir();
    final bins = <File>[];
    final tmps = <File>[];
    var total = 0;
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final path = entity.path;
      final isTmp = path.endsWith('.tmp');
      if (!isTmp && !path.endsWith('.bin')) continue;
      try {
        total += (await entity.stat()).size;
      } catch (_) {
        continue;
      }
      (isTmp ? tmps : bins).add(entity);
    }
    return (bins: bins, tmps: tmps, total: total);
  }

  /// بينزّل الحجم الكلي ويشيل الأقدم استخدامًا لحد ما ينزل تحت [trimToBytes].
  ///
  /// خطوتين: الأول بنشيل الكتابات الناقصة (.tmp) اللي فات عليها وقت كفاية
  /// إنها مش بتتكتب دلوقتي، وبعدين LRU على التنزيلات الكاملة.
  Future<void> _evictIfNeeded() async {
    try {
      final snapshot = await _collect();
      var total = snapshot.total;
      final cutoff = DateTime.now().subtract(const Duration(minutes: 10));
      for (final tmp in snapshot.tmps) {
        try {
          final stat = await tmp.stat();
          if (stat.modified.isAfter(cutoff)) continue;
          await tmp.delete();
          total -= stat.size;
        } catch (_) {
          // اتمسح في نفس اللحظة
        }
      }
      if (total <= maxBytes) return;
      final files = snapshot.bins;
      files.sort((a, b) {
        final am = a.statSync().modified;
        final bm = b.statSync().modified;
        return am.compareTo(bm);
      });
      for (final file in files) {
        if (total <= trimToBytes) break;
        try {
          final size = await file.length();
          await file.delete();
          total -= size;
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
  Future<int> sizeBytes() async {
    try {
      return (await _collect()).total;
    } catch (_) {
      return 0;
    }
  }

  /// مسح كاش المستخدم الحالي بس.
  Future<void> clear() async {
    try {
      final dir = await _ensureDir();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // مفيش حاجة تتشال
    }
    _dir = null;
    _inFlight.clear();
  }

  /// بيتنادى عند تغيير المستخدم: المجلد بيتغيّر مع الـ uid الجديد.
  void resetScope() {
    _dir = null;
    _inFlight.clear();
  }
}
