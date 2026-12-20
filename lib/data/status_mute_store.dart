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
