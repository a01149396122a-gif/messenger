import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// معاينة لينك واحدة (عنوان + وصف + صورة + اسم الموقع).
class LinkPreview {
  const LinkPreview({
    required this.url,
    this.title,
    this.description,
    this.image,
    this.siteName,
  });

  final String url;
  final String? title;
  final String? description;
  final String? image;
  final String? siteName;

  /// معاينة من غير عنوان ولا اسم موقع = مش مفيدة، مش بنعرضها.
  bool get isUseful =>
      (title?.trim().isNotEmpty ?? false) ||
      (siteName?.trim().isNotEmpty ?? false) ||
      (image?.trim().isNotEmpty ?? false);

  /// من صف في جدول `link_previews`.
  static LinkPreview? fromRow(Map<String, dynamic> row) {
    final url = row['url'] as String?;
    if (url == null || url.isEmpty) return null;
    final preview = LinkPreview(
      url: url,
      title: _text(row['title']),
      description: _text(row['description']),
      image: _text(row['image']),
      siteName: _text(row['site_name']),
    );
    return preview.isUseful ? preview : null;
  }

  /// من رد الدالة (`{ preview: {...} }`).
  static LinkPreview? fromFunctionData(Object? data) {
    if (data is! Map) return null;
    final raw = data['preview'];
    if (raw is! Map) return null;
    return fromRow(Map<String, dynamic>.from(raw));
  }

  static String? _text(Object? value) {
    final text = value?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }
}

/// أول لينك في نص الرسالة — بس لو الرسالة فيها لينك واحد.
///
/// لو فيها أكتر من لينك مش بنعرض كارت: مش واضح أنهي واحد فيهم،
/// والنص بيفضل مقروء عادي.
String? singleLinkIn(String text) {
  final matches = _linkPattern.allMatches(text);
  final seen = <String>{};
  String? only;
  for (final match in matches) {
    final cleaned = trimLink(match.group(0)!);
    if (cleaned.isEmpty) continue;
    final key = normalizeLink(cleaned);
    if (!seen.add(key)) continue;
    if (seen.length > 1) return null;
    only = cleaned;
  }
  return only;
}

/// بترمى علامات الترقيم اللي بتلزق في آخر اللينك في الكلام العربي/الإنجليزي.
String trimLink(String raw) {
  var value = raw.trim();
  const trailing = '.,;:!?)]}>»"\'،؛؟';
  while (value.isNotEmpty && trailing.contains(value[value.length - 1])) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

/// شكل اللينك اللي بنستخدمه كـ مفتاح: من غير fragment ولا سلاش زيادة.
///
/// نفس اللينك بهاشتاج أو بسلاش في الآخر لازم يتحسب واحد، وإلا الكاش
/// هيتكرر والكارت هيتحمّل مرتين.
String normalizeLink(String raw) {
  final trimmed = raw.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.host.isEmpty) return trimmed;
  var path = uri.path;
  if (path.endsWith('/') && path.length > 1) {
    path = path.substring(0, path.length - 1);
  }
  final normalized = Uri(
    scheme: uri.scheme.toLowerCase(),
    host: uri.host.toLowerCase(),
    port: uri.hasPort ? uri.port : null,
    path: path,
  ).toString();
  if (uri.hasQuery) return '$normalized?${uri.query}';
  return normalized;
}

/// بصمة اللينك — نفس العمود `url_hash` في الجدول.
String linkHash(String url) => sha256.convert(utf8.encode(normalizeLink(url))).toString();

final RegExp _linkPattern = RegExp(
  '''https?://[^\\s<>"']+''',
  caseSensitive: false,
);

/// المعاينات: كاش في الذاكرة للجلسة + كاش السيرفر (7 أيام) + الدالة.
///
/// نفس اللينك بيتطلب مرة واحدة بس مهما اتعرضت الرسالة كذا مرة:
/// الطلب الجاري نفسه هو اللي بيترجع، والنتيجة (حتى لو فاضية) بتتحفظ.
class LinkPreviewService {
  LinkPreviewService({
    SupabaseClient? client,
    Future<LinkPreview?> Function(String url)? loader,
  })  : _client = client,
        _loader = loader;

  static final LinkPreviewService instance = LinkPreviewService();

  /// صلاحية الكاش — نفس اللي في الدالة.
  static const Duration cacheTtl = Duration(days: 7);

  /// أقصى عدد معاينات محفوظة في الذاكرة، عشان الشات الطويل مياكلش رام.
  static const int maxCached = 200;

  final SupabaseClient? _client;
  final Future<LinkPreview?> Function(String url)? _loader;

  final Map<String, Future<LinkPreview?>> _pending = <String, Future<LinkPreview?>>{};
  final Map<String, LinkPreview?> _done = <String, LinkPreview?>{};

  /// مش بنلمس Supabase.instance في الباني: الاختبارات بتبني الشاشة من غير تهيئة.
  SupabaseClient? get _db {
    final injected = _client;
    if (injected != null) return injected;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// معاينة اللينك، أو null لو مفيش (أو حصل خطأ — الرسالة بتتعرض نص عادي).
  Future<LinkPreview?> previewFor(String url) {
    final key = normalizeLink(url);
    if (_done.containsKey(key)) return Future<LinkPreview?>.value(_done[key]);
    final pending = _pending[key];
    if (pending != null) return pending;

    final future = _load(key);
    _pending[key] = future;
    future.whenComplete(() => _pending.remove(key));
    return future;
  }

  /// بيتنده من الاختبارات وبين الجلسات — بيفضي الذاكرة.
  void clearMemoryCache() {
    _done.clear();
    _pending.clear();
  }

  Future<LinkPreview?> _load(String url) async {
    final preview = await (_loader ?? _loadFromBackend)(url);
    _remember(url, preview);
    return preview;
  }

  Future<LinkPreview?> _loadFromBackend(String url) async {
    final db = _db;
    if (db == null) return null;
    final cached = await _fromServerCache(db, url);
    if (cached != null) return cached;
    try {
      final response = await db.functions.invoke(
        'link-preview',
        body: <String, dynamic>{'url': url},
      );
      if (response.status != 200) return null;
      return LinkPreview.fromFunctionData(response.data);
    } catch (_) {
      return null;
    }
  }

  /// الكاش على السيرفر أولًا — أوفر من نداء الدالة.
  ///
  /// القراءة بتمر على RPC `get_link_preview` (صف واحد) مش على الجدول
  /// مباشرة: بعد patch_189 الجدول مقفول على العميل. وبنبعت **اللينك** مش
  /// البصمة — التطبيع وحساب الـhash بقوا في القاعدة (patch_191) عشان يبقى
  /// في نسخة واحدة بس، ومش نسختين لازم يفضلوا متطابقين للأبد.
  Future<LinkPreview?> _fromServerCache(SupabaseClient db, String url) async {
    try {
      final result = await db.rpc(
        'get_link_preview',
        params: <String, dynamic>{'p_url': url},
      );
      final Object? first =
          (result is List && result.isNotEmpty) ? result.first : null;
      if (first is! Map) return null;
      final row = Map<String, dynamic>.from(first);
      final fetchedAt = DateTime.tryParse(row['fetched_at'] as String? ?? '');
      if (fetchedAt == null) return null;
      final age = DateTime.now().toUtc().difference(fetchedAt.toUtc());
      if (age > cacheTtl) return null;
      return LinkPreview.fromRow(row);
    } catch (_) {
      return null;
    }
  }

  void _remember(String url, LinkPreview? preview) {
    if (_done.length >= maxCached) {
      final oldest = _done.keys.take(_done.length - maxCached + 1).toList();
      for (final key in oldest) {
        _done.remove(key);
      }
    }
    _done[url] = preview;
  }
}
