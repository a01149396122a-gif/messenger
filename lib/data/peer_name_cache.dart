import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// كاش أسماء الأشخاص على الجهاز (`uid → name`).
///
/// ليه موجود: اسم المتصل مش جاي في حدث المكالمة (لا البث ولا صف
/// `call_sessions`)، فالتطبيق بيجيبه من `profiles_public` برحلة شبكة.
/// اتقاس على الباك اند الحقيقي: ١٨٨–٥٨٠ مللي (وسط ~٤٩٠). في النافذة دي
/// المستخدم شايف «مكالمة صوتية» في الشاشة و«مكالمة جارية» في الإشعار وهو
/// مش عارف مين بيتصل.
///
/// والـisolate الخلفي (البوش والتطبيق مقفول) مالوش جلسة، فمش قادر يقرا
/// `profiles_public` بنفسه لو `caller_name` وصل فاضي. الكاش هنا هو الطريق
/// الوحيد اللي بيخلي الاسم يظهر في الحالة دي.
///
/// **أسماء بس.** مفيش رسايل ولا إيميلات ولا أرقام: القيمة اللي بتتخزن هي
/// `display_name` أو `username` زي ما هي في `profiles_public`، والمفتاح هو
/// معرّف المستخدم.
class PeerNameCache {
  PeerNameCache._();

  static final PeerNameCache instance = PeerNameCache._();

  static const String storageKey = 'peer_names_v1';

  /// سقف بسيط: الكاش ده تحسين عرض، مش قاعدة بيانات. الأقدم بيتشال الأول.
  static const int maxEntries = 200;

  final Map<String, String> _names = <String, String>{};

  bool _loaded = false;

  /// اتقرا من التخزين ولا لأ. لو لأ، [nameFor] بترجع فاضي (مفيش انتظار).
  bool get isLoaded => _loaded;

  @visibleForTesting
  void resetForTest() {
    _names.clear();
    _loaded = false;
  }

  @visibleForTesting
  int get length => _names.length;

  /// بيقرا الكاش مرة واحدة. بيتنادى من مسار المكالمات (وقت الإقلاع) ومن
  /// معالج البوش قبل ما يستخدمه.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      decoded.forEach((Object? key, Object? value) {
        if (key is! String || value is! String) return;
        final String name = value.trim();
        if (key.isEmpty || name.isEmpty) return;
        _names[key] = name;
      });
    } catch (error) {
      // كاش تالف أو تخزين مش متاح: بنكمل من غير كاش. المكالمة نفسها مش
      // متأثرة، والاسم بيرجع للسلوك القديم (رحلة شبكة أو نص عام).
      debugPrint('[PeerNameCache] load failed: $error');
    }
  }

  /// الاسم المخزّن، أو نص فاضي لو مش معانا.
  ///
  /// متزامنة عن قصد: مسار المكالمة الواردة لازم يبني الحالة في نفس اللحظة،
  /// وممنوع يستنى قراءة تخزين عشان اسم ممكن مايكونش موجود أصلًا.
  String nameFor(String uid) => _names[uid.trim()] ?? '';

  /// بيحفظ أسماء اتقرت أصلًا (مش قراءة زيادة). الفاضي بيتخطى.
  Future<void> remember(Map<String, String> names) async {
    bool changed = false;
    names.forEach((String uid, String name) {
      final String id = uid.trim();
      final String value = name.trim();
      if (id.isEmpty || value.isEmpty) return;
      if (_names[id] == value) return;
      _names[id] = value;
      changed = true;
    });
    if (!changed) return;
    _trim();
    await _save();
  }

  Future<void> rememberOne(String uid, String name) =>
      remember(<String, String>{uid: name});

  void _trim() {
    while (_names.length > maxEntries) {
      _names.remove(_names.keys.first);
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(_names));
    } catch (error) {
      debugPrint('[PeerNameCache] save failed: $error');
    }
  }

  /// اسم المتصل النهائي: اللي في حمولة البوش أولًا (أحدث وأدق)، وبعده
  /// الكاش، وبعده فاضي (المستدعي بيسيب سلوكه القديم).
  static String resolveCallerName({
    required String fromPayload,
    required String callerId,
    PeerNameCache? cache,
  }) {
    final String payload = fromPayload.trim();
    if (payload.isNotEmpty) return payload;
    return (cache ?? instance).nameFor(callerId);
  }
}
