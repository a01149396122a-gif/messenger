import 'package:shared_preferences/shared_preferences.dart';

import 'local_message_store.dart';

/// مسودة لكل محادثة، على الجهاز.
///
/// المسودة مش رسالة: مفيش داعي تترفع للسيرفر ولا تتزامن. اللي بيكتب
/// رسالة في المترو وبيقفل التطبيق لازم يلاقيها زي ما هي.
///
/// المفتاح مربوط بالمستخدم — حساب تاني على نفس الجهاز ما يشوفش مسودة
/// الأول (وده تسريب مش مجرد إزعاج).
class DraftStore {
  static String get _scope => LocalMessageStore.currentUser ?? 'anon';

  String _key(String chatId) => 'draft_v1_${_scope}_$chatId';

  /// كل المسودات للمستخدم الحالي: chatId → نص.
  Future<Map<String, String>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefix = 'draft_v1_${_scope}_';
      final result = <String, String>{};
      for (final key in prefs.getKeys()) {
        if (!key.startsWith(prefix)) continue;
        final text = prefs.getString(key);
        if (text == null || text.trim().isEmpty) continue;
        result[key.substring(prefix.length)] = text;
      }
      return result;
    } catch (_) {
      return <String, String>{};
    }
  }

  Future<String> load(String chatId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_key(chatId)) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> save(String chatId, String text) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (text.trim().isEmpty) {
        await prefs.remove(_key(chatId));
      } else {
        await prefs.setString(_key(chatId), text);
      }
    } catch (_) {
      // مسودة ضايعة مش كارثة
    }
  }

  Future<void> clear(String chatId) => save(chatId, '');

  /// وقت تسجيل الخروج: مسودات كل المستخدمين على الجهاز بتتشال.
  static Future<void> clearAllUsers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs
          .getKeys()
          .where((k) => k.startsWith('draft_v1_'))
          .toList();
      for (final key in keys) {
        await prefs.remove(key);
      }
    } catch (_) {
      // مفيش حاجة تتشال
    }
  }
}
