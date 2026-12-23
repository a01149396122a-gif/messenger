import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// كتم حالات أشخاص — على الجهاز.
///
/// الكتم اختيار شخصي للعرض، مش حاجة السيرفر محتاج يعرفها: الحالة نفسها
/// لسه موجودة واللي كتمها يقدر يشوفها لو فكّ الكتم. عشان كده بيتخزن محليًا
/// (زي مسودات الرسايل والكتم عن المحادثات اللي مش محتاج سيرفر).
class StatusMuteStore {
  StatusMuteStore({this.key = 'status_muted_authors', Set<String>? initial})
      : _cache = initial;

  final String key;

  String get _pendingKey => '${key}_pending';

  Set<String>? _cache;

  Future<Set<String>> load() async {
    final cached = _cache;
    if (cached != null) return cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(key) ?? const <String>[];
      final set = list.toSet();
      _cache = set;
      return set;
    } catch (_) {
      return <String>{};
    }
  }

  Future<bool> isMuted(String userId) async => (await load()).contains(userId);

  /// التغييرات اللي المستخدم عملها ولسه ما وصلتش السيرفر: userId → مكتوم؟
  ///
  /// بتتحفظ على الجهاز مع الكاش: من غير كده، تبديل حصل والنت قاطع كان
  /// بيضيع مع أول إعادة تشغيل (أول قراءة ناجحة بتستبدل الكاش بحالة السيرفر).
  Future<Map<String, bool>> loadPending() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingKey);
      if (raw == null || raw.isEmpty) return <String, bool>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, bool>{};
      final out = <String, bool>{};
      decoded.forEach((key, value) {
        if (key is String && value is bool) out[key] = value;
      });
      return out;
    } catch (_) {
      return <String, bool>{};
    }
  }

  Future<void> savePending(Map<String, bool> pending) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (pending.isEmpty) {
        await prefs.remove(_pendingKey);
      } else {
        await prefs.setString(_pendingKey, jsonEncode(pending));
      }
    } catch (_) {
      // مفيش تخزين: القائمة في الذاكرة لسه شغالة للجلسة دي.
    }
  }

  /// استبدال القائمة كلها (بعد قراءة السيرفر).
  Future<void> replaceAll(Set<String> ids) async {
    _cache = Set<String>.from(ids);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, _cache!.toList());
    } catch (_) {}
  }

  Future<Set<String>> toggle(String userId) async {
    final current = Set<String>.from(await load());
    if (!current.remove(userId)) current.add(userId);
    _cache = current;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, current.toList());
    } catch (_) {
      // مفيش تخزين (بيئة اختبار): الكاش في الذاكرة كفاية للجلسة.
    }
    return current;
  }

  Future<void> setMuted(String userId, bool muted) async {
    final current = Set<String>.from(await load());
    if (muted) {
      current.add(userId);
    } else {
      current.remove(userId);
    }
    _cache = current;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, current.toList());
    } catch (_) {}
  }
}
