import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// كاش لينكات الصور الموقّعة — على الجهاز، مش في الذاكرة بس.
///
/// ليه؟ على الويب الصورة بتترسم من لينك موقّع، واللينك بيتجاب من الشبكة.
/// الكاش القديم كان في الذاكرة (٤٥ دقيقة، ٦٤ مدخل)، فأول ما الصفحة تعمل
/// reload الكاش بيفضى وكل صورة بتستنى نداء شبكة من الأول — نفس سبب بطء
/// الأفاتار بالظبط، بس على الويب.
///
/// **وقت الانتهاء بيتحترم فعليًا.** اللينك الموقّع جواه توكن JWT فيه `exp`،
/// فبنقراه من التوكن. لو التوكن مش JWT (مزوّد تاني، أو لينك من غير توكن)
/// بنحسب مدة صلاحية من وقت الجلب ([_fallbackTtl]) — والمنتهي ما بيترجعش
/// أبدًا، لأن الصورة كانت هتفضل مكسورة والمستخدم مش فاهم ليه.
class SignedUrlCache {
  SignedUrlCache._();

  /// نسخة مستقلة للاختبارات (زي `AvatarStore.forTest`).
  @visibleForTesting
  SignedUrlCache.forTest();

  static final SignedUrlCache instance = SignedUrlCache._();

  static const String _storageKey = 'signed_url_cache_v1';

  /// مدة الصلاحية لما التوكن مش JWT. أقل من ٤٥ دقيقة (اللي كان الكاش
  /// القديم بيفترضها) عشان اللينك ما يموتش والطلب في الطريق.
  static const Duration _fallbackTtl = Duration(minutes: 40);

  /// هامش أمان بيتخصم من `exp`: لينك بيفضل صالح ثانية واحدة هو لينك ميت
  /// عمليًا (الطلب بياخد وقت).
  static const Duration _expiryMargin = Duration(seconds: 60);

  static const int _maxEntries = 64;

  final Map<String, _SignedUrlEntry> _entries = <String, _SignedUrlEntry>{};

  Future<void>? _hydrating;
  Future<void> _writeChain = Future<void>.value();

  @visibleForTesting
  Future<void> get hydrationDone => _hydrating ?? Future<void>.value();

  @visibleForTesting
  Future<void> get writesDone => _writeChain;

  /// تحميل المحفوظ مرة واحدة. اللي بيسأل مش لازم يستنى: [get] بتناديها.
  Future<void> ensureLoaded() => _hydrating ??= _hydrate();

  /// اللينك من الذاكرة بس (من غير انتظار) — للودجتس اللي عايزة ترسم
  /// فورًا لو اللينك موجود.
  String? peek(String path) {
    final entry = _entries[path];
    if (entry == null) return null;
    if (entry.isExpired(DateTime.now())) {
      _entries.remove(path);
      _persist();
      return null;
    }
    return entry.url;
  }

  /// اللينك الصالح، أو null لو مفيش أو انتهى (والمنتهي بيتشال).
  Future<String?> get(String path) async {
    await ensureLoaded();
    return peek(path);
  }

  /// بيحفظ لينك جديد بوقت انتهائه. المنتهي من الأول ما بيتحفظش.
  Future<void> put(String path, String url) async {
    if (path.isEmpty || url.isEmpty) return;
    final DateTime now = DateTime.now();
    final DateTime expiresAt = _expiryOf(url, now);
    if (!expiresAt.isAfter(now)) return;
    _entries[path] = _SignedUrlEntry(url, expiresAt);
    while (_entries.length > _maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    _persist();
  }

  /// مسح الكاش (خروج من الحساب): اللينكات موقّعة لحساب معيّن، فحساب تاني
  /// على نفس الجهاز ما يورثهاش.
  Future<void> clear() async {
    _entries.clear();
    _writeChain = _writeChain.then((_) async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.remove(_storageKey);
      } catch (_) {
        // مفيش تخزين.
      }
    });
  }

  // ---------------------------------------------------------------- داخلي

  Future<void> _hydrate() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final DateTime now = DateTime.now();
      decoded.forEach((Object? key, Object? value) {
        if (key is! String || key.isEmpty || value is! Map) return;
        final Object? url = value['url'];
        final Object? exp = value['exp'];
        if (url is! String || url.isEmpty || exp is! num) return;
        final DateTime expiresAt =
            DateTime.fromMillisecondsSinceEpoch(exp.toInt(), isUtc: true);
        // المنتهي ما بيتحملش أصلاً: كان هيتشال أول قراءة.
        if (!expiresAt.isAfter(now)) return;
        _entries[key] = _SignedUrlEntry(url, expiresAt);
      });
    } catch (_) {
      // تخزين تالف أو مش موجود: بنكمل من الشبكة زي الأول.
    }
  }

  void _persist() {
    final Map<String, Object> payload = <String, Object>{
      for (final MapEntry<String, _SignedUrlEntry> e in _entries.entries)
        e.key: <String, Object>{
          'url': e.value.url,
          'exp': e.value.expiresAt.millisecondsSinceEpoch,
        },
    };
    final String raw = jsonEncode(payload);
    _writeChain = _writeChain.then((_) async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString(_storageKey, raw);
      } catch (_) {
        // مفيش تخزين: الكاش بيرجع للذاكرة بس.
      }
    });
  }

  static DateTime _expiryOf(String url, DateTime now) {
    final DateTime? fromToken = _tokenExpiry(url);
    if (fromToken != null) {
      final DateTime usable = fromToken.subtract(_expiryMargin);
      return usable;
    }
    return now.add(_fallbackTtl);
  }

  /// `exp` من توكن Supabase الموقّع (`?token=<jwt>`)، وnull لو مش JWT.
  static DateTime? _tokenExpiry(String url) {
    try {
      final Uri? uri = Uri.tryParse(url);
      final String? token = uri?.queryParameters['token'];
      if (token == null || token.isEmpty) return null;
      final List<String> parts = token.split('.');
      if (parts.length < 2) return null;
      final String payload =
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      final Object? decoded = jsonDecode(payload);
      if (decoded is! Map) return null;
      final Object? exp = decoded['exp'];
      if (exp is! num) return null;
      return DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000,
          isUtc: true);
    } catch (_) {
      return null;
    }
  }
}

class _SignedUrlEntry {
  const _SignedUrlEntry(this.url, this.expiresAt);

  final String url;
  final DateTime expiresAt;

  bool isExpired(DateTime now) => !now.isBefore(expiresAt);
}
