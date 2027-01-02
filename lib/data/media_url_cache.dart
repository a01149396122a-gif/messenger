import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'signed_url_store_stub.dart'
    if (dart.library.io) 'signed_url_store_io.dart' as signed_url_store;

/// لينك قراءة موقّع محفوظ، ومعاه آخر لحظة يصلح فيها.
class CachedSignedUrl {
  const CachedSignedUrl({
    required this.url,
    required this.provider,
    required this.expiresAt,
    required this.usableUntil,
  });

  final String url;
  final String provider;

  /// وقت انتهاء اللينك زي ما السيرفر قاله.
  final DateTime expiresAt;

  /// آخر لحظة نستخدمه فيها: [expiresAt] ناقص هامش الأمان.
  final DateTime usableUntil;

  bool usableAt(DateTime now) => now.isBefore(usableUntil);
}

/// كاش لينكات القراءة الموقّعة.
///
/// ليه؟ كل عرض لصورة كان بيطلب توقيع جديد من `media-read-url`، والتوقيع
/// نفسه (نداء دالة على الحافة + استعلام خانة الحساب + توقيع S3) بياخد من
/// ثانية لستة. تنزيل البايتات من B2 بعد كده سريع، فالمدة اللي المستخدم
/// بيشوفها في المربع الرمادي هي التوقيع — وبتتكرر كل مرة يدخل ويخرج من
/// الشات، حتى لو هو اللي باعت الصورة.
///
/// اللينك صالح ٩٠٠ ثانية (`TTL_SECONDS` في `media-read-url`)، فإعادة
/// استخدامه آمنة طول ما إحنا جوّه الصلاحية. بنسيب هامش: بنستخدم الأقل بين
/// ٩٠٪ من عمر اللينك والعمر ناقص [safetyMargin]، عشان لينك ما يموتش وإحنا
/// بنستخدمه على شبكة بطيئة.
///
/// الأمان: السيرفر بيتحقق من الصلاحية **قبل** التوقيع، فاللينك المحفوظ
/// بيمثّل الحالة اللي وقت التوقيع بالظبط. عشان كده:
/// - اللي بيتخزن هو اللينك الناجح بس — مفيش كاش لنتيجة «ممنوع».
/// - أي ٤٠٣ من لينك محفوظ بيمسحه وبيتوقّع واحد جديد مرة واحدة
///   (`B2MediaStorage.download` و`MediaCache._downloadStreamed`).
/// - `MediaCache.clearMemoryCaches` بينده [clearAll] مع تغيير الحساب، عشان
///   حساب جديد ما يستخدمش لينك اتوقّع لحساب قبله.
///
/// المفتاح دايمًا المسار الثابت للمرفق، مش اللينك (قاعدة `AI_RULES`):
/// اللينك بيتغيّر كل توقيع، والمسار هو هوية المرفق.
///
/// **فيه كاشين لينكات في التطبيق، وده الفرق بينهم:**
/// - `lib/data/signed_url_cache.dart` (اسمه `SignedUrlCache`): للأفاتار
///   والحالات. بيخدم لينكات سوبابيز اللي جواها توكن JWT، وبيقرا `exp` من
///   التوكن، والـTTL الاحتياطي عنده ٤٠ دقيقة.
/// - الملف ده (`MediaUrlCache`): للميديا في طبقات التخزين. لينكات B2
///   مفيهاش JWT (الصلاحية في `X-Amz-Expires`)، و٤٠ دقيقة أطول من عمر
///   اللينك (٩٠٠ ثانية) = لينك ميت بيتعرض للمستخدم. عشان كده هنا وقت
///   الانتهاء بييجي من اللي وقّع (السيرفر أو الطبقة)، مش من التوكن.
/// الاتنين لسه لازمين لحد ما يتوحّدوا في كاش واحد بياخد `expiresAt` من
/// برّه — بند تنظيف، مش جزء من الإصلاح ده.
///
/// الساعة بتتحدد من برّه ([now] في كل نداء) عشان الاختبار يتحكم فيها زي
/// باقي الخدمات اللي بتاخد `Clock`.
class MediaUrlCache {
  MediaUrlCache({
    this.storeId = 'default',
    int capacity = defaultCapacity,
    this.safetyMargin = const Duration(seconds: 60), // design-lint: ok (هامش صلاحية، مش حركة)
    this.lifetimeRatio = 0.9,
    Future<String?> Function(String storeId)? readStore,
    Future<void> Function(String storeId, String data)? writeStore,
    Future<void> Function(String storeId)? clearStore,
  })  : capacity = capacity < 1 ? 1 : capacity,
        _readStore = readStore ?? signed_url_store.readSignedUrlStore,
        _writeStore = writeStore ?? signed_url_store.writeSignedUrlStore,
        _clearStore = clearStore ?? signed_url_store.clearSignedUrlStore {
    _live.add(this);
  }

  /// كل الكاشات اللي اتعملت في العملية دي.
  ///
  /// الكاش مش واحد عام مقصود: كل طبقة تخزين (B2 / سوبابيز / الملصقات)
  /// ليها كاشها وملفها، والاختبار اللي بيعمل `B2MediaStorage` جديد بياخد
  /// كاش نضيف من غير ما يتلوّث بكاش تست قبله.
  static final List<MediaUrlCache> _live = <MediaUrlCache>[];

  /// بيمسح كل الكاشات (تغيير حساب أو مسح تخزين).
  static void clearAll() {
    for (final MediaUrlCache cache in List<MediaUrlCache>.of(_live)) {
      cache.clear();
    }
  }

  /// اسم ملف التخزين على القرص. كل طبقة تخزين اسمها لوحدها عشان ملف
  /// ما يكتبش فوق ملف.
  final String storeId;

  /// السقف الافتراضي: شات فيه مئات الصور بيفضل مغطّى، والذاكرة محدودة.
  static const int defaultCapacity = 400;

  /// أقصى عدد لينكات محفوظة في الرام (LRU).
  final int capacity;

  /// الهامش اللي بنسيبه قبل انتهاء اللينك.
  final Duration safetyMargin;

  /// نسبة العمر اللي بنستخدمها (٩٠٪ افتراضيًا).
  final double lifetimeRatio;

  /// مخزن القرص. بيتحقن في الاختبار عشان التخزين الدائم يتغطى من غير
  /// `path_provider`.
  final Future<String?> Function(String storeId) _readStore;
  final Future<void> Function(String storeId, String data) _writeStore;
  final Future<void> Function(String storeId) _clearStore;

  /// الأحدث استخدامًا في الآخر: `LinkedHashMap` بترتيب الإدخال، وأي قراءة
  /// بتعيد الإدخال في الآخر.
  final LinkedHashMap<String, CachedSignedUrl> _entries =
      LinkedHashMap<String, CachedSignedUrl>();

  /// عدّادات تشخيص للاختبارات والقياس بس.
  static int debugHits = 0;
  static int debugMisses = 0;
  static int debugEvictions = 0;

  static void debugReset() {
    debugHits = 0;
    debugMisses = 0;
    debugEvictions = 0;
  }

  Future<void>? _restore;
  bool _restored = false;
  bool _writing = false;
  bool _dirty = false;
  int _generation = 0;

  /// عدد اللينكات في الرام دلوقتي.
  int get length => _entries.length;

  /// مفتاح التخزين: المسار الثابت، ومعاه الباكت لو اتحدد.
  ///
  /// الباكت جزء من المفتاح لما يكون معروف، لأن نفس شكل المسار ممكن يتكرر
  /// في باكتين (`chat-media` و`stickers`) وساعتها لينك مكان لينك.
  static String keyFor(String path, {String? bucketId}) =>
      bucketId == null || bucketId.isEmpty ? path : '$bucketId|$path';

  /// بيقرا الكاش من القرص مرة واحدة في عمر العملية.
  ///
  /// الفشل مش خطأ: الويب مالوش قرص، وملف تالف بيتجاهل.
  Future<void> ensureRestored() {
    if (_restored) return Future<void>.value();
    return _restore ??= _restoreOnce();
  }

  /// اللينك المحفوظ للمسار، أو null لو مفيش أو انتهت صلاحيته.
  ///
  /// القراءة بتحرّك المسار لآخر الطابور (LRU).
  CachedSignedUrl? lookup(String path, {String? bucketId, required DateTime now}) {
    final String key = keyFor(path, bucketId: bucketId);
    final CachedSignedUrl? entry = _entries.remove(key);
    if (entry == null) {
      debugMisses++;
      return null;
    }
    if (!entry.usableAt(now)) {
      // انتهت صلاحيته وإحنا قاعدين: بيتشال بدل ما يفضل ياكل مكان.
      debugMisses++;
      _persistSoon();
      return null;
    }
    debugHits++;
    _entries[key] = entry;
    return entry;
  }

  /// بيحفظ لينك ناجح. الصلاحية القصيرة جدًا مش بتتحفظ — مفيش فايدة منها
  /// وبتزوّد ضوضاء في الكاش.
  void store(
    String path, {
    required String url,
    required String provider,
    required DateTime expiresAt,
    required DateTime now,
    String? bucketId,
  }) {
    if (url.isEmpty) return;
    final Duration usableFor = _usableFor(expiresAt.difference(now));
    if (usableFor <= Duration.zero) return;
    final String key = keyFor(path, bucketId: bucketId);
    _entries.remove(key);
    _entries[key] = CachedSignedUrl(
      url: url,
      provider: provider,
      expiresAt: expiresAt,
      usableUntil: now.add(usableFor),
    );
    _trim(now);
    _persistSoon();
  }

  /// بيمسح مسار واحد — بيتنادى لما لينك محفوظ يرجع ٤٠٣.
  void remove(String path, {String? bucketId}) {
    final String key = keyFor(path, bucketId: bucketId);
    if (_entries.remove(key) != null) _persistSoon();
  }

  /// بيمسح كل حاجة، من الرام ومن القرص.
  ///
  /// بيتنادى مع تغيير الحساب ومسح التخزين: لينك اتوقّع لحساب مايصحّش
  /// يفضل على الجهاز لحساب تاني.
  void clear() {
    _entries.clear();
    _generation++;
    _dirty = false;
    unawaited(_clearStore(storeId));
  }

  Duration _usableFor(Duration lifetime) {
    final Duration ratio = lifetime * lifetimeRatio;
    final Duration margin = lifetime - safetyMargin;
    return ratio < margin ? ratio : margin;
  }

  /// بينزّل الأقدم استخدامًا لحد السقف، وبيشيل المنتهي في نفس المرور.
  void _trim(DateTime now) {
    _entries.removeWhere((String _, CachedSignedUrl entry) {
      if (entry.usableAt(now)) return false;
      debugEvictions++;
      return true;
    });
    while (_entries.length > capacity) {
      _entries.remove(_entries.keys.first);
      debugEvictions++;
    }
  }

  Future<void> _restoreOnce() async {
    try {
      final String? raw = await _readStore(storeId);
      if (raw != null && raw.isNotEmpty) {
        final Object? decoded = jsonDecode(raw);
        if (decoded is Map) {
          final Object? entries = decoded['entries'];
          if (entries is Map) {
            for (final MapEntry<Object?, Object?> row in entries.entries) {
              final Object? value = row.value;
              if (value is! Map) continue;
              final Object? url = value['u'];
              final Object? expires = value['e'];
              final Object? usable = value['v'];
              if (url is! String || url.isEmpty) continue;
              if (expires is! int || usable is! int) continue;
              _entries[row.key.toString()] = CachedSignedUrl(
                url: url,
                provider: value['p'] is String ? value['p'] as String : 'b2',
                expiresAt: DateTime.fromMillisecondsSinceEpoch(expires),
                usableUntil: DateTime.fromMillisecondsSinceEpoch(usable),
              );
            }
            // المنتهي بيتشال من أول قراءة أو أول حفظ؛ هنا بس السقف.
            while (_entries.length > capacity) {
              _entries.remove(_entries.keys.first);
              debugEvictions++;
            }
          }
        }
      }
    } catch (_) {
      // ملف تالف أو قرص مش متاح (الويب): بنكمل بكاش فاضي.
    } finally {
      _restored = true;
    }
  }

  String _encode() {
    return jsonEncode(<String, Object?>{
      'version': 1,
      'entries': <String, Object?>{
        for (final MapEntry<String, CachedSignedUrl> row in _entries.entries)
          row.key: <String, Object?>{
            'u': row.value.url,
            'p': row.value.provider,
            'e': row.value.expiresAt.millisecondsSinceEpoch,
            'v': row.value.usableUntil.millisecondsSinceEpoch,
          },
      },
    });
  }

  /// كتابة واحدة في المرة: خمس صور بتتوقّع مع بعض مش معناها خمس كتابات
  /// متزاحمة على نفس الملف.
  void _persistSoon() {
    _dirty = true;
    if (_writing) return;
    unawaited(_drainPersist());
  }

  Future<void> _drainPersist() async {
    _writing = true;
    try {
      while (_dirty) {
        _dirty = false;
        final int generation = _generation;
        await _writeStore(storeId, _encode());
        if (generation != _generation) {
          // الكاش اتمسح وإحنا بنكتب: الملف اللي لسه اتكتب بيشيل حالة
          // قديمة، فبيتشال هو كمان.
          await _clearStore(storeId);
        }
      }
    } catch (_) {
      // القرص مش متاح: الكاش في الرام شغال، والجلسة الجاية هتوقّع من جديد.
    } finally {
      _writing = false;
    }
  }
}
