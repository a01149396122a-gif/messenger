import 'package:flutter/foundation.dart' show visibleForTesting;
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

  /// للتجربة: بيتستبدل بدالة بتتأخر في الرد عشان نتأكد إن تغيير المستخدم
  /// في نص الطلب مش بيكتب (أو بيقرا) في مكان حساب تاني.
  @visibleForTesting
  static Future<SharedPreferences> Function() debugPrefs =
      SharedPreferences.getInstance;

  String _key(String chatId, String scope) => 'manual_unread_v1_${scope}_$chatId';

  /// كل المحادثات المعلّمة كغير مقروءة للمستخدم الحالي.
  Future<Set<String>> loadAll() async {
    // النطاق والبادئة بيتحسبوا قبل الـawait: الحساب ممكن يتغير في النص.
    final scope = _scope;
    final prefix = 'manual_unread_v1_${scope}_';
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return <String>{};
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
    final scope = _scope;
    final key = _key(chatId, scope);
    try {
      final prefs = await debugPrefs();
      // المستخدم اتغير في نص الطلب: العلامة دي كانت هتتحط على حساب تاني.
      if (scope != _scope) return;
      await prefs.setBool(key, true);
    } catch (_) {
      // مفيش تخزين (اختبار أو جهاز من غير مساحة): العلامة بتفضل في
      // الذاكرة في الشاشة الحالية، ومش بنمنع المستخدم بحاجة.
    }
  }

  Future<void> clear(String chatId) async {
    final scope = _scope;
    final key = _key(chatId, scope);
    try {
      final prefs = await debugPrefs();
      // المستخدم اتغير في نص الطلب: المسح ده بتاع حساب تاني.
      if (scope != _scope) return;
      await prefs.remove(key);
    } catch (_) {
      // نفس السبب: مفيش حاجة تتعمل.
    }
  }
}
