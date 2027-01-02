import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'crash_reporting.dart';
import 'offline_error.dart';

/// صورة GIF واحدة جاهزة للإرسال.
class GifItem {
  const GifItem({
    required this.id,
    required this.title,
    required this.previewUrl,
    required this.fullUrl,
    this.width,
    this.height,
  });

  /// معرّف Giphy — بيمنع تكرار نفس الـGIF في الشبكة وبيتستخدم كاسم الملف.
  final String id;
  final String title;

  /// نسخة صغيرة للشبكة (مئات الكيلوبايت) — الشبكة بتحمّل دي مش الأصل.
  final String previewUrl;

  /// النسخة اللي بتتبعت فعلًا في المحادثة.
  final String fullUrl;

  final int? width;
  final int? height;

  /// نسبة العرض/الطول — الشبكة بتستخدمها عشان البلاطة تاخد شكل الـGIF
  /// الحقيقي بدل ما كلهم يبقوا مربعات مقصوصة.
  double get aspectRatio {
    final int? w = width;
    final int? h = height;
    if (w == null || h == null || w <= 0 || h <= 0) return 1;
    return (w / h).clamp(0.5, 2.0);
  }
}

/// سبب تعذّر جلب الـGIF — كل حالة ليها نص مختلف في اللوحة، مفيش رسالة
/// عامة مبهمة.
enum GifFailure {
  /// مفيش مفتاح Giphy مضبوط أصلًا (التطبيق متبني من غير `GIPHY_API_KEY`،
  /// ومفيش مفتاح في `app_remote_config`).
  noKey,

  /// الشبكة قطعت أو الطلب اتأخر.
  offline,

  /// السيرفر رد بخطأ (مفتاح مرفوض، حد الاستخدام، 5xx…).
  server,
}

class GifException implements Exception {
  const GifException(this.failure, {this.detail});

  final GifFailure failure;
  final String? detail;
}

/// بحث وترندينج GIF من Giphy.
///
/// ليه Giphy: هو اللي واتساب نفسه بيستخدمه، وواجهته بتدّي نسخة معاينة
/// صغيرة ونسخة أصل، فالشبكة بتحمّل الصغيرة والرسالة بترفع الأصل.
///
/// الطريق الأساسي: Supabase Edge Function `gif-proxy` — المفتاح سر على
/// السيرفر (`GIPHY_API_KEY`)، ومش بيوصل للتطبيق ولا للنسخة الويب (الريبو
/// عام والويب مفتوح، فأي مفتاح في العميل معناه إن أي حد يستهلكه).
///
/// للتنمية المحلية بس: `--dart-define=GIPHY_API_KEY=...` أو مفتاح في صف
/// `app_remote_config` (`payload.gifs.api_key`) بيتخطى الدالة ويتكلم مع
/// Giphy مباشرة. المفتاحين بيتقروا مرة واحدة عند أول فتح لتاب GIF (مش عند
/// فتح اللوحة — شرط عدم تبطئة الفتح).
///
/// مفيش مفتاح افتراضي مكتوب في الكود: مفاتيح Giphy التجريبية القديمة بترجع
/// 401.
class GifService {
  GifService._();

  /// للاختبارات بس: الـconstructor الخاص بيمنع أي fake يرث من الكلاس، وكان
  /// ده سبب إن مسار إرسال الـGIF مكانش قابل للتست من الأول.
  @visibleForTesting
  GifService.forTest();

  /// مش `final`: التست بيحط fake ويرجّع الأصلي في `tearDown`.
  @visibleForTesting
  static GifService instance = GifService._();

  static const String _host = 'https://api.giphy.com/v1/gifs';

  /// المفتاح اللي بيتبني مع النسخة (اختياري).
  static const String _buildKey = String.fromEnvironment('GIPHY_API_KEY');

  /// كاش النتائج في الذاكرة: رجوع المستخدم لنفس البحث في نفس الجلسة ما
  /// بيبعتش طلب تاني، والترندينج بيتحمّل مرة واحدة.
  final Map<String, List<GifItem>> _cache = <String, List<GifItem>>{};
  final Map<String, int> _total = <String, int>{};

  /// المفتاح المقروء من السيرفر (null = لسه ما اتقراش).
  String? _remoteKey;
  bool _remoteKeyRead = false;

  /// العميل بيتعمل عند أول طلب مش مع إنشاء الخدمة: `http.Client()` بيفتح
  /// موارد، والخدمة دي singleton بتتعمل قبل أي اختبار.
  http.Client? _client;

  http.Client get _http => _client ??= http.Client();

  /// للاختبارات: عميل HTTP وهمي بدل الشبكة.
  void debugOverrideClient(http.Client client) => _client = client;

  /// اسمح للاختبارات تحط مفتاح من غير شبكة.
  void debugSetKey(String? key) {
    _remoteKey = key;
    _remoteKeyRead = true;
  }

  void clearCache() {
    _cache.clear();
    _total.clear();
  }

  /// المفتاح الفعّال، أو null لو مفيش.
  ///
  /// في الـrelease بيرجع null دايمًا: `gif-proxy` هو اللي بيكلم Giphy والمفتاح
  /// سر على السيرفر. أي مفتاح في العميل بيتحوّل جوه الـbinary
  /// (`--dart-define`) أو يبقى مقروء لأي مستخدم مسجّل (`app_remote_config`).
  /// الحارس هنا قبل أي مسار تاني، مش بعده.
  Future<String?> apiKey() async {
    if (!kDebugMode) return null;
    if (_buildKey.trim().isNotEmpty) return _buildKey.trim();
    if (_remoteKeyRead) return _remoteKey;
    _remoteKeyRead = true;
    // للتطوير المحلي: مفتاح في `payload.gifs.api_key` بيتخطى الدالة.
    try {
      final row = await Supabase.instance.client
          .from('app_remote_config')
          .select('payload')
          .eq('config_key', 'global')
          .maybeSingle();
      final Object? payload = row?['payload'];
      if (payload is Map) {
        final Object? gifs = payload['gifs'];
        if (gifs is Map) {
          final Object? key = gifs['api_key'];
          if (key is String && key.trim().isNotEmpty) {
            _remoteKey = key.trim();
          }
        }
      }
    } catch (error, stack) {
      // مفيش سيرفر/صلاحية/جدول: اللوحة بتقول «مفيش مفتاح» بدل ما تفشل.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'gif.remoteKey');
      }
    }
    return _remoteKey;
  }

  /// ترندينج أو بحث. [query] فاضي = ترندينج.
  ///
  /// بيرمي [GifException] بسبب مفهوم، واللي بيستدعي بيعرضه للمستخدم.
  Future<List<GifItem>> load({
    String query = '',
    int offset = 0,
    int limit = 24,
  }) async {
    final String q = query.trim();
    final String cacheKey = '${q.toLowerCase()}|$offset|$limit';
    final List<GifItem>? cached = _cache[cacheKey];
    if (cached != null) return cached;

    final String? key = await apiKey();
    if (key == null) {
      // مفيش مفتاح في العميل: الدالة على السيرفر هي اللي بتتكلم مع Giphy.
      return _loadViaFunction(q: q, offset: offset, limit: limit, cacheKey: cacheKey);
    }

    final Uri uri = q.isEmpty
        ? Uri.parse('$_host/trending?api_key=$key&limit=$limit&offset=$offset'
            '&rating=pg-13')
        : Uri.parse('$_host/search?api_key=$key&q=${Uri.encodeQueryComponent(q)}'
            '&limit=$limit&offset=$offset&rating=pg-13&lang=ar');

    http.Response response;
    try {
      response = await _http.get(uri).timeout(const Duration(seconds: 10));
    } catch (error) {
      if (isOfflineError(error)) {
        throw const GifException(GifFailure.offline);
      }
      throw GifException(GifFailure.server, detail: error.runtimeType.toString());
    }
    if (response.statusCode != 200) {
      throw GifException(
        GifFailure.server,
        detail: 'HTTP ${response.statusCode}',
      );
    }
    final Object? decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) throw const GifException(GifFailure.server);
    final Object? data = decoded['data'];
    final List<GifItem> items = <GifItem>[
      if (data is List)
        for (final Object? raw in data)
          if (raw is Map) ...<GifItem>[
            if (_parse(raw) case final GifItem gif) gif,
          ],
    ];
    final Object? pagination = decoded['pagination'];
    final Object? totalCount =
        pagination is Map ? pagination['total_count'] : null;
    _total[cacheKey] = totalCount is num ? totalCount.toInt() : items.length;
    _cache[cacheKey] = items;
    return items;
  }

  /// الطريق الأساسي: `gif-proxy` على Supabase.
  ///
  /// بيرمي [GifException] بسبب مفهوم — «الدالة مش منشورة» غير «السيرفر
  /// رفض» غير «الشبكة قطعت».
  Future<List<GifItem>> _loadViaFunction({
    required String q,
    required int offset,
    required int limit,
    required String cacheKey,
  }) async {
    final Object? body;
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'gif-proxy',
        queryParameters: <String, String>{
          'action': q.isEmpty ? 'trending' : 'search',
          'q': q,
          'limit': '$limit',
          'offset': '$offset',
        },
      );
      body = response.data;
    } catch (error) {
      if (isOfflineError(error)) {
        throw const GifException(GifFailure.offline);
      }
      // الدالة مش منشورة أو الشبكة رفضت: مفيش مفتاح ولا نتيجة.
      throw GifException(
        GifFailure.noKey,
        detail: error.runtimeType.toString(),
      );
    }
    if (body is! Map) throw const GifException(GifFailure.server);
    final Object? rawItems = body['items'];
    if (rawItems is! List) throw const GifException(GifFailure.server);
    final List<GifItem> items = <GifItem>[
      for (final Object? raw in rawItems)
        if (raw is Map && _parseFunctionItem(raw) != null)
          _parseFunctionItem(raw)!,
    ];
    final Object? next = body['nextOffset'];
    _total[cacheKey] = next is num ? next.toInt() : offset + items.length;
    _cache[cacheKey] = items;
    return items;
  }

  /// عنصر جاي من الدالة (أسماء الحقول camelCase) — مش من رد Giphy الخام.
  static GifItem? _parseFunctionItem(Map<dynamic, dynamic> raw) {
    final Object? id = raw['id'];
    final Object? preview = raw['previewUrl'];
    final Object? original = raw['originalUrl'];
    if (id is! String || id.isEmpty) return null;
    if (preview is! String || preview.isEmpty) return null;
    if (original is! String || original.isEmpty) return null;
    final Object? w = raw['width'];
    final Object? h = raw['height'];
    final Object? title = raw['title'];
    return GifItem(
      id: id,
      title: title is String ? title : '',
      previewUrl: preview,
      fullUrl: original,
      width: w is num ? w.toInt() : null,
      height: h is num ? h.toInt() : null,
    );
  }

  /// فيه صفحة تانية لنفس البحث؟
  bool hasMore({String query = '', int offset = 0, int limit = 24}) {
    final int? total =
        _total['${query.trim().toLowerCase()}|$offset|$limit'];
    if (total == null) return false;
    return offset + limit < total;
  }

  /// بايتات الـGIF اللي هتتبعت في المحادثة.
  Future<List<int>> download(GifItem gif) async {
    final http.Response response;
    try {
      response =
          await _http.get(Uri.parse(gif.fullUrl)).timeout(const Duration(seconds: 20));
    } catch (error) {
      if (isOfflineError(error)) throw const GifException(GifFailure.offline);
      throw GifException(GifFailure.server, detail: error.runtimeType.toString());
    }
    if (response.statusCode != 200) {
      throw GifException(GifFailure.server, detail: 'HTTP ${response.statusCode}');
    }
    return response.bodyBytes;
  }

  static GifItem? _parse(Map<dynamic, dynamic> raw) {
    final Object? id = raw['id'];
    final Object? images = raw['images'];
    if (id is! String || images is! Map) return null;
    Map<dynamic, dynamic>? pick(String name) {
      final Object? value = images[name];
      return value is Map ? value : null;
    }

    String? urlOf(String name) {
      final Object? url = pick(name)?['url'];
      return url is String && url.isNotEmpty ? url : null;
    }

    final String? preview = urlOf('fixed_width') ?? urlOf('downsized');
    final String? full =
        urlOf('downsized_medium') ?? urlOf('original') ?? preview;
    if (preview == null || full == null) return null;
    final Map<dynamic, dynamic>? original = pick('original') ?? pick('fixed_width');
    final Object? w = original?['width'];
    final Object? h = original?['height'];
    final Object? title = raw['title'];
    return GifItem(
      id: id,
      title: title is String ? title : '',
      previewUrl: preview,
      fullUrl: full,
      width: w is String ? int.tryParse(w) : (w is num ? w.toInt() : null),
      height: h is String ? int.tryParse(h) : (h is num ? h.toInt() : null),
    );
  }
}
