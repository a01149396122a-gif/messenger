import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/auto_download_settings.dart';
import '../../data/media_cache.dart';
import '../../data/media_failure.dart';
import '../../data/network_status.dart';
import '../../data/media_service.dart';
import '../../data/media_download_preferences.dart';
import '../../data/media_storage.dart';
import '../../data/wall_clock.dart';
import '../../theme/tokens.dart';

/// الغلاف المشترك لفك صور العرض المحلي (أصل أو ملف) بحجم الرسم × كثافة
/// الشاشة.
///
/// `Image.asset(width:, height:)` بيحدد **مكان الرسم** بس: الصورة بتتفك
/// بحجمها الأصلي في الرام وبعدين تتصغّر. ملصق ٥١٢×٥١٢ = ~١ ميجا لكل ملصق
/// ظاهر. `ResizeImage` بتخلّي الفك نفسه على المقاس المطلوب.
///
/// `policy: fit` مش `exact`: ملصق مش مربع (٥١٢×٢٥٦) ما يتفعصش مربع قبل
/// `BoxFit.contain`. على الويب المتصفح هو اللي بيتحكم في الفك.
ImageProvider decodedProvider(
  ImageProvider raw, {
  required double logicalWidth,
  double? logicalHeight,
  required double devicePixelRatio,
}) {
  if (kIsWeb) return raw;
  final double h = logicalHeight ?? logicalWidth;
  return ResizeImage(
    raw,
    width: math.max(1, (logicalWidth * devicePixelRatio).round()),
    height: math.max(1, (h * devicePixelRatio).round()),
    policy: ResizeImagePolicy.fit,
  );
}

/// نفس [decodedProvider] لمسار أصل في الـAPK.
ImageProvider assetDecoded(
  String path, {
  required double logicalWidth,
  double? logicalHeight,
  required double devicePixelRatio,
}) =>
    decodedProvider(
      AssetImage(path),
      logicalWidth: logicalWidth,
      logicalHeight: logicalHeight,
      devicePixelRatio: devicePixelRatio,
    );

/// بُعد فك الترميز بالبكسل الفعلي = المقاس المنطقي المعروض × كثافة الشاشة.
///
/// صورة 200dp على شاشة 2x بتتفك 400px. من غير الحساب ده Flutter بيفك
/// الصورة بأبعادها الأصلية (4000px مثلًا = 48 ميجا للصورة الواحدة).
/// null معناها: المقاس مش معروف، فسيب Flutter يفك بأبعاده.
int? decodeCachePixels(BuildContext context, double? logical) {
  // على الويب ممنوع cacheWidth/cacheHeight: وجودهم بيجبر Flutter يقرا
  // بايتات الصورة بـfetch (ومحتاج CORS من B2)، بينما من غيرهم المتصفح
  // بيرسم <img> عادي ومش محتاج CORS. ده كان سبب إن المصغّرات ما بتظهرش
  // على الويب خالص.
  if (kIsWeb) return null;
  if (logical == null || !logical.isFinite || logical <= 0) return null;
  return (logical * MediaQuery.devicePixelRatioOf(context)).round();
}

/// صورة من كاش القرص.
///
/// أول مرة بتتنزّل، وبعدها بتفتح من الملف على الجهاز فورًا — حتى لو
/// التطبيق اتقفل وفتح، وحتى لو مفيش نت.
class CachedMediaImage extends StatefulWidget {
  const CachedMediaImage({
    super.key,
    required this.path,
    this.bucket,
    this.width,
    this.height,
    this.decodeWidth,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
    this.errorBuilder,
    this.tapToLoadBuilder,
    this.onTap,
    this.kind = MediaKind.images,
    this.alwaysLoad = false,
    this.semanticLabel,
    this.onFirstFrame,
    this.clock = const SystemClock(),
  });

  /// مسار الملف جوه باكت chat-media.
  final String path;

  /// الباكت لو معروف. null معناها: جرّب باكت المحادثات وبعده باكت
  /// الملصقات — الملصقات مسارها شكل مختلف بس نفس شكل الصورة.
  final String? bucket;
  final double? width;
  final double? height;

  /// سقف عرض الفك (بالبكسل المنطقي) لما الصورة مش محجوز لها عرض ثابت.
  ///
  /// بيسري على فك الترميز بس، مش على الرسم: [width] لو موجود بيسبقه،
  /// والصورة بتفضل بتاخد مقاسها الطبيعي في التخطيط. بيتستخدم في الفقاعة
  /// اللي ميتاداتها ناقصة — الصورة بتتعرض بعرضها الأصلي بسقف
  /// `ChatMediaMetrics.maxWidth`، فالفك بيتحصر في السقف ده.
  final double? decodeWidth;

  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;

  /// بديل [errorWidget] لما الشاشة محتاجة تفرّق بين أنواع الفشل (صلاحية /
  /// شبكة / ملف تلف). بياخد سبب التخزين الخام، والودجت اللي بيدخّله هو
  /// اللي بيصنّفه. لو موجود بيسبق [errorWidget].
  final Widget Function(BuildContext context, String? reason)? errorBuilder;

  /// بديل زرار «نزّل» الافتراضي لما التحميل التلقائي مقفول: الشاشة بتعرض
  /// نوع المحتوى وزرار «افحص المحتوى» بنفسها. [load] بينزّل فعلًا.
  final Widget Function(BuildContext context, VoidCallback load)?
      tapToLoadBuilder;
  final VoidCallback? onTap;

  /// نوع الميديا: بيحدّد إعداد التنزيل التلقائي اللي بيتطبّق.
  final MediaKind kind;

  /// المستخدم فتح الحاجة بنفسه (معرض الملصقات مثلًا): تحميل صريح،
  /// مش تنزيل تلقائي، فبيتعدّى الإعداد.
  final bool alwaysLoad;

  /// اسم الصورة لقارئ الشاشة. null = صورة ديكور، مش بتتعلن.
  final String? semanticLabel;

  /// بيتنادى مرة واحدة لما أول فريم يترسم فعلًا.
  ///
  /// الشات بيستخدمه عشان يشيل علامة الفشل اللي على التك: الصورة اللي
  /// رجعت اترسمت بعد فشل (شبكة رجعت، أو «جرّب تاني» نجح) مالهاش أي
  /// معنى إنها تفضل متعلّمة كفشل. بيتنادى جوه البناء، فالمستدعي مؤجّل
  /// الشغل لآخر الفريم.
  final VoidCallback? onFirstFrame;

  /// الساعة اللي كاش اللينك الموقّع بيقيس عليها (بتتحقن في الاختبار).
  final Clock clock;

  /// عدّادات تشخيص للاختبارات بس (زي MediaCache.debugDir).
  /// مش بتأثر على أي حاجة في الإنتاج.
  static int debugMounts = 0;
  static int debugLoads = 0;
  static int debugDecodes = 0;

  /// إطارات اترسم فيها هيكل تحميل بدل الصورة رغم إن الصورة على الجهاز:
  /// ده اللي المستخدم بيشوفه «إعادة تحميل» مع كل سكرول.
  static int debugPlaceholderFrames = 0;

  static void debugReset() {
    debugMounts = 0;
    debugLoads = 0;
    debugDecodes = 0;
    debugPlaceholderFrames = 0;
  }

  /// للاختبارات: كاش اللينك الموقّع static، فمدخل اتكتب بساعة تست بيفضل
  /// شايلها للعملية كلها — التست اللي بعده يلاقي ساعة مش ساعته.
  @visibleForTesting
  static void debugClearWebUrls() => _CachedMediaImageState.clearWebUrls();

  /// عدد محاولات جلب اللينك الموقّع (الشرح الكامل في الحالة).
  static const int signedUrlAttempts = _CachedMediaImageState.signedUrlAttempts;

  /// اللينك الموقّع مع محاولة تانية — الواجهة العامة للاختبار.
  @visibleForTesting
  static Future<String?> signedUrlWithRetry(
    Future<String?> Function(String path, String? bucket) call,
    String path,
    String? bucket, {
    int attempts = _CachedMediaImageState.signedUrlAttempts,
    Duration delay = _CachedMediaImageState.signedUrlRetryDelay,
  }) =>
      _CachedMediaImageState.signedUrlWithRetry(
        call,
        path,
        bucket,
        attempts: attempts,
        delay: delay,
      );

  @override
  State<CachedMediaImage> createState() => _CachedMediaImageState();

  /// مسح اللينك الموقّع المحفوظ لمسار واحد — «حاول تاني» على الويب.
  ///
  /// من غير المسح ده الضغط بيرجع نفس اللينك من كاش الرام، فالمستخدم بيدوس
  /// وما بيحصلش ولا طلب شبكة (الزرار يبان ميّت).
  static void forgetWebUrl(String path, String? bucket) =>
      _CachedMediaImageState.forgetWebUrl(path, bucket);
}

class _CachedMediaImageState extends State<CachedMediaImage> {
  /// نتيجة التحميل: المصدر (File أو لينك) وهل جه من الشبكة في النداء ده.
  Future<({Object? source, bool fromNetwork})>? _future;

  /// آخر تحميل جه من الشبكة فعلًا: هو الوحيد اللي بياخد fade. صورة على
  /// الديسك بتظهر فورًا حتى لو الـRAM cache طردها أثناء سكرول سريع.
  bool _fromNetwork = false;

  /// آخر محاولة فشلت. لما الشبكة ترجع بنحاول لوحدنا.
  bool _loadFailed = false;

  /// الشبكة رجعت بعد فشل: من غير ده الصورة تفضل مربع مكسور لحد ما
  /// المستخدم يقفل الشات ويفتحه تاني، رغم إن كل حاجة بقت شغالة.
  StreamSubscription<bool>? _networkSub;

  /// على الويب الصورة بتترسم من لينك موقّع، واللينك بيتغير كل ما نطلبه.
  /// والمفتاح اللي Flutter بيستخدمه للصورة هو اللينك نفسه — فلينك جديد =
  /// صورة جديدة = spinner وفلicker وتنزيل تاني لنفس الملف. بنحتفظ باللينك
  /// لكل مسار لحد ما يقرب يموت، فالمفتاح يفضل ثابت.
  static final Map<String, MediaUrl> _webUrls = <String, MediaUrl>{};

  /// سقف اللينكات المحفوظة: من غير سقف الخريطة بتكبر مع كل صورة اتفتحت
  /// في الجلسة (كل مسار بيسيب مدخل لحد ما التطبيق يتقفل).
  static const int maxCachedWebUrls = 200;

  static bool _clearRegistered = false;

  static void _registerClearOnce() {
    if (_clearRegistered) return;
    _clearRegistered = true;
    MediaCache.registerMemoryCache(() {
      clearWebUrls();
      clearCorrupt();
      clearGone();
    });
  }

  /// بيمسح كاش اللينكات الموقّعة — مع كاش الميديا ومع تسجيل الخروج
  /// (جهاز مشترك مايفضلش فيه لينكات صور حد تاني).
  static void clearWebUrls() => _webUrls.clear();

  /// مسح اللينك الموقّع المحفوظ لمسار واحد — «حاول تاني» على الويب.
  ///
  /// من غير المسح ده الضغط بيرجع نفس اللينك المنتهي من الكاش، فالمستخدم
  /// بيدوس وما بيحصلش ولا طلب شبكة.
  static void forgetWebUrl(String path, String? bucket) {
    _CachedMediaImageState._webUrls
        .remove(_CachedMediaImageState._webKey(path, bucket));
  }

  /// مسارات اتأكدنا إن نسخة السيرفر منها تالفة.
  ///
  /// من غيرها الحلقة كانت: فك فشل → مسح من الكاش → «جرّب تاني» بينزّل
  /// نفس البايتات التالفة → فك فشل… إعادة تنزيل لا نهائية.
  static final Set<String> _corrupt = <String>{};

  static void clearCorrupt() => _corrupt.clear();

  /// مسارات اتأكدنا إنها مش موجودة أو مش مدعومة (400/404/`bad_path`).
  ///
  /// مفيش إعادة طلب ليها في الجلسة دي: الرد واحد مش هيتغير، وكل محاولة
  /// كانت بتعيد نفس الفشل — فالمستخدم يشوف المحاولة بتتكرر من غير فايدة.
  static final Set<String> _gone = <String>{};

  static void clearGone() => _gone.clear();

  /// بيمسح لينك واحد بعينه: لينك رجّع صورة مكسورة لازم ما يفضلش محفوظ
  /// ١٠ دقايق — المحاولة الجاية لازم تجيب لينك جديد.
  void _forgetWebUrl(String path, String? bucket) {
    _webUrls.remove(_webKey(path, bucket));
  }



  static String _webKey(String path, String? bucket) =>
      bucket == null ? path : '$bucket|$path';

  /// عدد محاولات جلب اللينك الموقّع قبل ما نقول للمستخدم «تعذّر التحميل».
  ///
  /// العيب اللي الرقم ده بيقفله: أول ما الرسالة تظهر، `signedUrl` بترجع null
  /// (الجلسة لسه بتترمّم، أو الـRPC لسه في السكة)، و`_load` كانت ترجّع
  /// مصدر فاضي — وده كان بيترجم فورًا لمربع «صورة مكسورة» ~٤ ثواني قبل
  /// اللودر والفريم. المستخدم بيشوف «التطبيق فشل» في كل رسالة ميديا.
  /// المحاولة التانية بتخلي الحالة «بيحمّل» (لودر) لحد ما يبقى فيه فشل
  /// حقيقي.
  static const int signedUrlAttempts = 2;
  static const Duration signedUrlRetryDelay =
      Duration(milliseconds: 400); // design-lint: ok (مهلة شبكة، مش حركة)

  Future<String?> _webUrl(String path, String? bucket) async {
    _registerClearOnce();
    final key = _webKey(path, bucket);
    final cached = _webUrls[key];
    if (cached != null && !cached.expired) {
      return cached.url;
    }
    final String? url = await signedUrlWithRetry(_signedUrl, path, bucket);
    if (url == null) {
      // **السبب مش بيضيع.** `signedUrl` بترجّع null، والتصنيف في الفقاعة
      // بيقرا `lastFailureFor(path)` — من غير التسجيل ده كان 401
      // `not_signed_in` بيتقرا «مجهول» فالمستخدم يفضل في شات بجلسة ميتة.
      MediaCache.instance.recordFailure(
        path,
        MediaService.instance.lastSignedUrlFailure ?? 'signed_url_unavailable',
      );
    } else {
      MediaCache.instance.clearFailure(path);
    }
    if (url != null) {
      // سقف قبل الإضافة: أقدم مدخل بيمشي الأول.
      while (_webUrls.length >= maxCachedWebUrls) {
        _webUrls.remove(_webUrls.keys.first);
      }
      // 15 دقيقة صلاحية اللينك؛ بنستخدم 10 عشان ما نوصلش للحظة الموت.
      _webUrls[key] = MediaUrl.signed(
        url: url,
        provider: 'web-cache',
        clock: widget.clock,
        lifetime: const Duration(minutes: 10), // design-lint: ok (مؤقت أو مهلة، مش حركة)
      );
    }
    return url;
  }

  /// اللينك الموقّع مع محاولة تانية قبل الاستسلام.
  ///
  /// مفصولة عن النداء نفسه عشان الاختبار يثبت السلوك (محاولة أولى فاضية ←
  /// محاولة تانية) من غير شبكة ولا متصفح.
  @visibleForTesting
  static Future<String?> signedUrlWithRetry(
    Future<String?> Function(String path, String? bucket) call,
    String path,
    String? bucket, {
    int attempts = signedUrlAttempts,
    Duration delay = signedUrlRetryDelay,
  }) async {
    String? url;
    for (var attempt = 1; attempt <= attempts; attempt++) {
      url = await call(path, bucket);
      if (url != null && url.isNotEmpty) return url;
      // **فشل جلسة (401 `not_signed_in`) مالوش محاولة تانية.** المحاولة
      // التانية بعد ٤٠٠ مللي بترجع نفس الـ401 (التوكن هو هو)، فبتضاعف
      // الطلبات الفاشلة على باقة المستخدم من غير أي فرصة نجاح. الحل مش
      // إعادة المحاولة، الحل خروج نظيف — والطبقة اللي فوق بتعمله.
      final String? failure = MediaService.instance.lastSignedUrlFailure;
      if (failure != null && failure.contains('401')) return null;
      if (attempt < attempts) await Future<void>.delayed(delay);
    }
    return url;
  }

  /// نداء اللينك الموقّع. `@visibleForTesting` عشان الاختبار يقدر يحقن
  /// فشل أول محاولة ونجاح التانية من غير شبكة ولا جلسة.
  @visibleForTesting
  static Future<String?> Function(String path, String? bucket)? debugSignedUrl;

  Future<String?> _signedUrl(String path, String? bucket) {
    final override = debugSignedUrl;
    if (override != null) return override(path, bucket);
    return MediaService.instance.signedUrl(path, bucketId: bucket);
  }

  // Stickers are part of the existing sticker picker, not message attachments.
  /// آخر صورة اترسمت: بتفضل على الشاشة لحد ما البديل يجهز، بدل ما
  /// تتشال وتتحمّل من الأول مع كل إعادة تحميل.
  Object? _shown;

  /// تحميلات شغّالة لنفس المسار: أي طلب تاني في نفس اللحظة بيستنى نفسه.
  ///
  /// من غيرها «حاول تاني» كان بيعمل ٤ طلبات لدوسة واحدة: المربع اليدوي
  /// بيتشال فيتبني ويدجت جديد ويبدأ تحميل، والفشل بيرجّعه فيبدأ تحميل
  /// تاني — والاتنين بيطلّعوا نفس اللينك الموقّع في نفس اللحظة.
  static final Map<String, Future<({Object? source, bool fromNetwork})>>
      _inFlightLoads = <String, Future<({Object? source, bool fromNetwork})>>{};

  Future<({Object? source, bool fromNetwork})> _load({
    bool manual = false,
  }) {
    final String key = '${widget.bucket}|${widget.path}|$manual';
    final Future<({Object? source, bool fromNetwork})>? running =
        _inFlightLoads[key];
    if (running != null) return running;
    final Future<({Object? source, bool fromNetwork})> future =
        _loadOnce(manual: manual);
    _inFlightLoads[key] = future;
    return future.whenComplete(() {
      if (identical(_inFlightLoads[key], future)) _inFlightLoads.remove(key);
    });
  }

  Future<({Object? source, bool fromNetwork})> _loadOnce({
    bool manual = false,
  }) async {
    CachedMediaImage.debugLoads++;
    final path = widget.path;
    final bucket = widget.bucket;
    // مسار معروف إنه مش موجود: بلاسهولدر من غير أي طلب شبكة.
    if (_gone.contains(_webKey(path, bucket))) throw const _MediaGone();
    final cache = MediaCache.instance;
    if (!manual && !widget.alwaysLoad) {
      if (!kIsWeb) {
        final cached = await cache.lookup(path, bucketId: bucket);
        if (cached != null) return (source: cached, fromNetwork: false);
      }
      if (!await MediaDownloadPreferences.instance.permits(widget.kind)) {
        throw const _DownloadOnTap();
      }
    }
    if (kIsWeb) {
      final url = await _webUrl(path, bucket);
      return (source: url, fromNetwork: url != null);
    }
    final got = await cache.getWithSource(path, bucketId: bucket);
    return (source: got.file, fromNetwork: got.fromNetwork);
  }

  /// إعادة المحاولة أو التنزيل اليدوي.
  ///
  /// جسم `setState` لازم يرجّع `void`: `setState(() => _future = _load())`
  /// بيرجّع الـFuture، والـframework بيرمي عليه في وضع التطوير قبل ما يعلّم
  /// الودجت إنه محتاج بناء — فالزرار بيبان ميّت (الطلب بيمشي والشاشة ما
  /// بتتحدّثش).
  void _reload({bool manual = false}) {
    setState(() {
      _resetStall();
      _future = _load(manual: manual);
    });
  }

  @override
  void initState() {
    super.initState();
    // التسجيل بيتعمل هنا كمان مش في `_webUrl` بس: على الموبايل مفيش
    // لينكات موقّعة، فالدالة دي ما كانتش بتتنادى أبدًا، وكاش الملفات
    // التالفة (`_corrupt`) ما كانش بيتسجّل في سجل التنظيف — يعني ما
    // بيتمسحش مع تسجيل الخروج ولا مع مسح الكاش.
    _registerClearOnce();
    CachedMediaImage.debugMounts++;
    _future = _load();
    _networkSub = NetworkStatus.instance.changes.listen((online) {
      if (!online || !_loadFailed || !mounted) return;
      // ملف مش موجود مش هيرجع برجوع الشبكة — مفيش داعي نعيد الطلب.
      if (_gone.contains(_webKey(widget.path, widget.bucket))) return;
      _reload();
    });
  }

  // مؤقّت انتظار أول فريم من لينك الشبكة.
  //
  // على الويب الصورة بتترسم بـ<img> من غير مؤقّت: لو الطلب علّق (شبكة
  // بطيئة أو B2 واقف)، الـplaceholder بيفضل مكان الصورة للأبد من غير
  // خطأ ولا «جرّب تاني» — وده عكس المطلوب. المؤقّت ده بيحوّل الحالة
  // لـ`_failed` بنفس مسار الفشل اللي فيه السبب وإعادة المحاولة.
  static const stallTimeout = Duration(seconds: 20); // design-lint: ok (مهلة، مش حركة)
  Timer? _stallTimer;
  bool _frameArrived = false;
  bool _stalled = false;

  void _resetStall() {
    _stallTimer?.cancel();
    _stallTimer = null;
    _frameArrived = false;
    _stalled = false;
  }

  void _armStallWatchdog() {
    if (_frameArrived || _stallTimer != null) return;
    _stallTimer = Timer(stallTimeout, () {
      if (!mounted || _frameArrived) return;
      setState(() => _stalled = true);
    });
  }

  @override
  void dispose() {
    _stallTimer?.cancel();
    unawaited(_networkSub?.cancel());
    super.dispose();
  }

  @override
  void didUpdateWidget(CachedMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path || oldWidget.bucket != widget.bucket) {
      // صورة المسار القديم ما تفضلش معروضة، وعلم الفشل القديم ما يلزقش
      // على الصورة الجديدة (كان بيوقف إعادة المحاولة عند رجوع النت).
      _shown = null;
      _loadFailed = false;
      _resetStall();
      _future = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    // الملف اتأكدنا منه قبل كده في الجلسة دي: بنرسمه من أول إطار، من غير
    // Future ومن غير هيكل تحميل. قبل كده كل رجوع لصورة في السكرول كان
    // بيعمل بحث قرص asynchronous ويعرض السبينر لحين ما يخلص — ده اللي
    // المستخدم بيشوفه «إعادة تحميل» مع إن الملف على الجهاز.
    final File? known =
        MediaCache.instance.cachedFileFor(widget.path, bucketId: widget.bucket);
    if (known != null) {
      _shown = known;
      _fromNetwork = false;
      return _picture(context, known);
    }
    return FutureBuilder<({Object? source, bool fromNetwork})>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.error is _DownloadOnTap) {
          final builder = widget.tapToLoadBuilder;
          if (builder != null) {
            return builder(
              context,
              () => _reload(manual: true),
            );
          }
          return SizedBox(
            width: widget.width,
            height: widget.height ?? 92,
            child: Center(
                child: TextButton.icon(
              icon: const Icon(Icons.download_outlined),
              label: const Text('نزّل'),
              // على الفقاعة الخضراء الفاتحة لون الزر الافتراضي (أخضر على
              // أخضر) تباينه ضعيف — بنستخدم لون النص الأساسي للفقاعة.
              style: TextButton.styleFrom(
                foregroundColor: context.colors.bubbleIncomingText,
              ),
              onPressed: () => _reload(manual: true),
            )),
          );
        }
        if (snapshot.error is _MediaGone) return _failed(context);
        final loaded = snapshot.data?.source;
        if (loaded != null) {
          _shown = loaded;
          _loadFailed = false;
        }
        _fromNetwork = snapshot.data?.fromNetwork ?? _fromNetwork;
        final source = loaded ??
            (snapshot.connectionState == ConnectionState.waiting
                ? _shown
                : null);
        if (source == null) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            CachedMediaImage.debugPlaceholderFrames++;
            return widget.placeholder ??
                SizedBox(
                  width: widget.width,
                  height: widget.height,
                  child: const Center(
                    child: SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                );
          }
          return _failed(context);
        }
        return _picture(context, source);
      },
    );
  }

  /// الودجت النهائي لمصدر جاهز (ملف أو لينك) — نفس الرسم في الحالتين:
  /// أول إطار من كاش الرام، وبعد بحث asynchronous.
  Widget _picture(BuildContext context, Object source) {
    // الطلب علّق من غير فريم: نفس مسار الفشل (سبب + «جرّب تاني») بدل
    // placeholder أبدي.
    if (_stalled) return _failed(context);
    // فشل الرسم (فك ترميز صورة تالفة مثلًا) لازم يعدّي على نفس مسار
    // `errorBuilder` اللي بيوصّل `onError` للفقاعة. قبل كده كان بيرجّع
    // `errorWidget` وبس، فالصورة تبان مكسورة والتك يفضل ✓ نجاح لأن
    // الشات عمره ما عرف إن العرض فشل.
    Widget broken(
      BuildContext context,
      Object error,
      StackTrace? stack, {
      String? reason,
    }) {
      final builder = widget.errorBuilder;
      if (builder != null) {
        return builder(
          context,
          reason ?? MediaCache.instance.lastFailureFor(widget.path),
        );
      }
      return widget.errorWidget ??
          SizedBox(
            width: widget.width,
            height: widget.height,
            child: const Center(child: Icon(Icons.broken_image_outlined)),
          );
    }
    Widget framed(Widget child, int? frame) {
      // مفيش فريم لسه: الـplaceholder بيفضل في مكان الصورة بدل مربع
      // فاضي بين اللينك وأول رسم.
      if (frame != null && !_frameArrived) {
        _frameArrived = true;
        _stallTimer?.cancel();
        _stallTimer = null;
        widget.onFirstFrame?.call();
      }
      if (frame == null) {
        return widget.placeholder ??
            SizedBox(width: widget.width, height: widget.height);
      }
      // fade للصور الجاية من الشبكة بس. الصورة اللي على الديسك بتظهر
      // فورًا: `wasSynchronouslyLoaded` بترجع false حتى لملف محلي لو
      // الـRAM ImageCache كان طرده أثناء سكرول سريع، والفيد في الحالة
      // دي بيبان وميض.
      if (!_fromNetwork) return child;
      final motion = context.motion;
      return TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: motion.locked ? Duration.zero : motion.fast,
        curve: motion.enterCurve,
        builder: (context, value, inner) =>
            Opacity(opacity: value, child: inner),
        child: child,
      );
    }

    if (source is String) _armStallWatchdog();
    final Widget image = source is String
        ? Image.network(source,
            semanticLabel: widget.semanticLabel,
            gaplessPlayback: true,
            frameBuilder: (context, child, frame, _) => framed(child, frame),
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            // من غير cacheWidth الصورة بتتفك بأبعادها الأصلية على الويب
            // (صورة 4000px عشان تتعرض في 200px) = ذاكرة وGPU على الفاضي.
            cacheWidth: _decodeWidth(context),
            cacheHeight: _decodeHeight(context),
            // على الويب Flutter بيقرا بايتات الصورة بـfetch، وB2 مش
            // راجع `Access-Control-Allow-Origin`، فالقراءة بتفشل
            // والمصغرة بتقع على errorWidget رغم إن الرابط 200. الاستراتيجية
            // دي بترسم <img> عادي (مش محتاج CORS) لما الفشل ده يحصل.
            errorBuilder: (context, error, stack) {
              // بنسجّل السبب بدل ما الفشل يعدي صامت.
              debugPrint(
                'media image failed: ${source.split('?').first} → $error',
              );
              // لينك مكسور ما يفضلش في الكاش: الدوس على «جرّب تاني»
              // كان بيرجّع نفس اللينك الميت.
              _forgetWebUrl(widget.path, widget.bucket);
              // على الويب الصورة بتيجي بـ`Image.network`، فالصورة التالفة
              // بتفشل هنا مش في مسار الملف. `NetworkImageLoadException`
              // معناها الطلب نفسه فشل (شبكة/كود حالة) — أي خطأ تاني معناه
              // البايتات وصلت والفك هو اللي وقع = الملف تلف. من غير التفرقة
              // دي الفقاعة كانت بتقول «مش قادر أحمّل الملف» + «حاول تاني»
              // على ملف مش هيتحمّل أبدًا (اتأكد على الويب ٢ يناير).
              final bool bytesArrived = error is! NetworkImageLoadException;
              return broken(
                context,
                error,
                stack,
                reason: bytesArrived ? 'corrupt' : null,
              );
            })
        : Image(
            image: _decodedFile(context, source as File),
            semanticLabel: widget.semanticLabel,
            gaplessPlayback: true,
            frameBuilder: (context, child, frame, _) => framed(child, frame),
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            // ملف اتقرأ وفشل فكّه (تالف): بيتشال من الكاش عشان
            // «جرّب تاني» ينزّله من جديد بدل ما يقرا نفس التالف.
            errorBuilder: (context, error, stack) {
              debugPrint('media image decode failed: ${widget.path} → $error');
              // مرة واحدة بس: الملف التالف بيتشال من الكاش عشان
              // «جرّب تاني» ينزّله من جديد، لكن لو رجع تالف تاني
              // الحلقة بتقف والفقاعة بتفضل مكسورة برسالة.
              final String key = _webKey(widget.path, widget.bucket);
              // بايتات وصلت وفكّها فشل = الملف نفسه تالف. إعادة المحاولة
              // بتنزّل نفس التالف، فمفيش «حاول تاني» بعد المحاولة الواحدة
              // دي: الفقاعة بتقول «الملف تلف» وخلاص. (السبب مش بيتسجّل في
              // الكاش عن قصد: `evict` بيمسح الأسباب، والتصنيف هنا مضمون.)
              if (_corrupt.add(key)) {
                unawaited(
                  MediaCache.instance
                      .evict(widget.path, bucketId: widget.bucket),
                );
                // الملف كان في مذكرة «موجود» وطلع مش موجود (اتشال من بره):
                // منرجعش نعرض مربع مكسور، بنسأل الكاش من الأول مرة واحدة.
                _shown = null;
                if (mounted) {
                  _reload();
                }
              }
              return broken(context, error, stack, reason: 'corrupt');
            },
          );
    if (widget.onTap == null) return image;
    return GestureDetector(onTap: widget.onTap, child: image);
  }

  /// حالة الفشل: مش مربع فاضي للأبد.
  ///
  /// بيعرض الشكل اللي الفقاعة حددته (أو أيقونة مكسورة)، وفوقه سطر
  /// «تعذّر التحميل — جرّب تاني»، والدوس بيعيد المحاولة. السبب اللي جاي
  /// من التخزين بيتسجّل في اللوج بدل ما الفشل يعدّي صامت.
  Widget _failed(BuildContext context) {
    _loadFailed = true;
    final reason = MediaCache.instance.lastFailureFor(widget.path);
    debugPrint('media image failed: ${widget.path} -> ${reason ?? 'unknown'}');
    // المسار مش موجود/مش مدعوم: بلاسهولدر ثابت من غير «جرّب تاني».
    // أي نوع تاني (شبكة/مجهول) بيتعاد عليه لما الشبكة ترجع.
    final MediaFailureKind kind = classifyMediaFailure(reason);
    final bool retryable = mediaFailureRetryable(kind);
    if (!retryable) _gone.add(_webKey(widget.path, widget.bucket));
    final builder = widget.errorBuilder;
    final Widget body;
    if (builder != null) {
      // الشاشة مسؤولة عن الشكل، وإحنا بنضمن إن الدوس يعيد المحاولة.
      body = builder(context, reason);
    } else {
      body = Stack(
        alignment: Alignment.center,
        children: <Widget>[
          widget.errorWidget ??
              SizedBox(
                width: widget.width,
                height: widget.height,
                child: const Center(child: Icon(Icons.broken_image_outlined)),
              ),
          Positioned(
            left: Space.u8,
            right: Space.u8,
            bottom: Space.u8,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                retryable
                    ? 'تعذّر التحميل — جرّب تاني'
                    : mediaFailureLabel(kind),
                textAlign: TextAlign.center,
                style: context.typography.caption
                    .copyWith(color: context.colors.textSecondary),
              ),
            ),
          ),
        ],
      );
    }
    if (!retryable) return body;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _reload(manual: true),
      child: body,
    );
  }

  /// الملف بحد فك بعدّته البكسل، مع الحفاظ على نسبة الصورة.
  ///
  /// تمرير `cacheWidth` و`cacheHeight` مع بعض على `Image.file` بيستخدم
  /// `ResizeImagePolicy.exact` — والـexact بيمط الصورة لمقاس الصندوق بالظبط
  /// زي `BoxFit.fill` لو نسبة الصورة مختلفة. ملصق 200×100 في مربع 64×64
  /// كان بيتفك 64×64 مضغوط. `fit` بتحافظ على النسبة وبرضه بتحصر الفك في
  /// المقاس اللي جاي من [_decodeWidth] و[_decodeHeight].
  ImageProvider _decodedFile(BuildContext context, File file) {
    final int? width = _decodeWidth(context);
    final int? height = _decodeHeight(context);
    if (width == null && height == null) return _CountedFileImage(file);
    return ResizeImage(
      _CountedFileImage(file),
      width: width,
      height: height,
      policy: ResizeImagePolicy.fit,
    );
  }

  /// عرض/ارتفاع الفك: المقاس المعروض × كثافة الشاشة.
  ///
  /// قبل كده كان ×3 ثابت، فصورة 200dp على شاشة 2x بتتفك 600px بدل 400px
  /// = 2.25 ضعف الذاكرة، والارتفاع كان من غير سقف خالص.
  int? _decodeWidth(BuildContext context) =>
      decodeCachePixels(context, widget.width ?? widget.decodeWidth);

  int? _decodeHeight(BuildContext context) =>
      decodeCachePixels(context, widget.height);
}

/// FileImage بيعدّ محاولات الفك: `loadImage` بيتنادى على cache miss بس،
/// فكل نداء = فك ترميز حقيقي (مش إعادة استخدام من كاش الرام).
class _CountedFileImage extends FileImage {
  const _CountedFileImage(super.file);

  @override
  ImageStreamCompleter loadImage(FileImage key, ImageDecoderCallback decode) {
    CachedMediaImage.debugDecodes++;
    return super.loadImage(key, decode);
  }

  @override
  ImageStreamCompleter loadBuffer(FileImage key, DecoderBufferCallback decode) {
    CachedMediaImage.debugDecodes++;
    return super.loadBuffer(key, decode);
  }
}

class _DownloadOnTap implements Exception {
  const _DownloadOnTap();
}

/// مسار معروف إنه مش موجود/مش مدعوم: بنعرض الفشل من غير طلب شبكة.
class _MediaGone implements Exception {
  const _MediaGone();
}
