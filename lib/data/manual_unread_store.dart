import 'package:shared_preferences/shared_preferences.dart';

import 'local_message_store.dart';

/// المحادثات اللي أنا «علّمتها كغير مقروءة» بإيدي، على الجهاز.
///
/// ليه محلي ومش على السيرفر: علامة القراءة في السيرفر هي اللي بيقراها
/// الطرف التاني عشان يشوف «تمت القراءة». لو رجّعتها لورا عشان الشارة
/// ترجع عندي، علامة القراءة عنده بترجع «وصلت» تاني — ده غلط: أنا شفت
/// الرسالة، أنا بس عايز افتكرها.
///
/// فالتعليم محلي بالكامل، ومربوط بالمستخدم (حساب تاني على نفس الجهاز
/// مايشوفش علامات الأول)، وبيتشال أول ما المحادثة تتفتح.
class ManualUnreadStore {
  ManualUnreadStore._();

  static final ManualUnreadStore instance = ManualUnreadStore._();

  static String get _scope => LocalMessageStore.currentUser ?? 'anon';

  String _key(String chatId) => 'manual_unread_v1_${_scope}_$chatId';

  /// كل المحادثات المعلّمة كغير مقروءة للمستخدم الحالي.
  Future<Set<String>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefix = 'manual_unread_v1_${_scope}_';
      return prefs
          .getKeys()
          .where((key) => key.startsWith(prefix) && prefs.getBool(key) == true)
          .map((key) => key.substring(prefix.length))
          .toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> mark(String chatId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key(chatId), true);
    } catch (_) {
      // مفيش تخزين (اختبار أو جهاز من غير مساحة): العلامة بتفضل في
      // الذاكرة في الشاشة الحالية، ومش بنمنع المستخدم بحاجة.
    }
  }

  Future<void> clear(String chatId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key(chatId));
    } catch (_) {
      // نفس السبب: مفيش حاجة تتعمل.
    }
  }
}
