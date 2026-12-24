import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

/// الرسايل اللي المستخدم طلب «احتفظ بالرسالة» عليها.
///
/// رسايل الشات المختفي بتتشال لما `expiresAt` يعدّي، والاحتفاظ لازم يمنع
/// الشيل ده فعلًا — مش زرار بيقول «اتحفظت» وبعدها الرسالة تختفي مع الوقت.
/// التخزين محلي (prefs) لأن الحالة دي تخص الجهاز: مفيش عمود على السيرفر
/// للاحتفاظ، ومحاولة ادعاء عكسه بتخلي الزرار وهمي.
class KeptMessages {
  KeptMessages._();

  static final KeptMessages instance = KeptMessages._();

  static const String _key = 'kept_message_ids';

  Set<String>? _cache;

  Future<Set<String>> _load() async {
    final cached = _cache;
    if (cached != null) return cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(_key) ?? const <String>[];
      return _cache = stored.toSet();
    } catch (_) {
      return _cache = <String>{};
    }
  }

  /// بيتنادى من مسار عرض الرسايل: بيحمّل المجموعة مرة واحدة قبل الفلترة.
  Future<void> preload() => _load();

  bool contains(String messageId) => _cache?.contains(messageId) ?? false;

  /// المجموعة المحمّلة، أو فاضية لو لسه ما اتحمّلتش.
  Set<String> get current => _cache ?? const <String>{};

  Future<bool> keep(String messageId) async {
    final ids = <String>{...await _load(), messageId};
    _cache = ids;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, ids.toList(growable: false));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> unkeep(String messageId) async {
    final ids = <String>{...await _load()}..remove(messageId);
    _cache = ids;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, ids.toList(growable: false));
      return true;
    } catch (_) {
      return false;
    }
  }
}
