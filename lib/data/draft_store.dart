import 'package:flutter/foundation.dart' show visibleForTesting;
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

  /// للتجربة: بيتستبدل بدالة بتتأخر في الرد عشان نتأكد إن تغيير المستخدم
  /// في نص الطلب مش بيكتب (أو بيقرا) في مكان حساب تاني.
  @visibleForTesting
  static Future<SharedPreferences> Function() debugPrefs =
      SharedPreferences.getInstance;

  String _key(String chatId, String scope) => 'draft_v1_${scope}_$chatId';

  /// كل المسودات للمستخدم الحالي: chatId → نص.
  Future<Map<String, String>> loadAll() async {
    // النطاق والمفتاح بيتحسبوا قبل الـawait: `getInstance` ممكن تاخد وقت،
    // ولو المستخدم سجّل خروج (أو حساب تاني دخل) في النص، القايمة كانت
    // هترجع بمفاتيح حساب تاني.
    final scope = _scope;
    final prefix = 'draft_v1_${scope}_';
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return <String, String>{};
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
    final scope = _scope;
    final key = _key(chatId, scope);
    try {
      final prefs = await debugPrefs();
      // الحساب اتغير في نص الطلب: المفتاح ده بقى بتاع حد تاني.
      if (scope != _scope) return '';
      return prefs.getString(key) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> save(String chatId, String text) async {
    final scope = _scope;
    final key = _key(chatId, scope);
    try {
      final prefs = await debugPrefs();
      // المستخدم اتغير في نص الطلب: الكتابة دي بقت في المكان الغلط.
      if (scope != _scope) return;
      if (text.trim().isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, text);
      }
    } catch (_) {
      // مسودة ضايعة مش كارثة
    }
  }

  Future<void> clear(String chatId) => save(chatId, '');

  /// وقت تسجيل الخروج: مسودات كل المستخدمين على الجهاز بتتشال.
  static Future<void> clearAllUsers() async {
    try {
      final prefs = await debugPrefs();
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
