import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

/// نتيجة آخر فحص لكود الدعوة (`is_allowed`)، محفوظة على الجهاز لكل مستخدم.
///
/// ليه: الفحص ده مش شرط لرسم قايمة المحادثات — بيحدد بس شريط/شاشة كود
/// الدعوة. وكان بيتبعت في الموجة الأولى من الإقلاع وكان أبطأ طلب فيها
/// (٨٥٨ مللي في قياس بناء ٣٠٣ على الويب). والقيمة مش بتتغير كل فتحة:
/// الحساب اللي فعّل الكود بيفضل مفعّل.
///
/// **بنحفظ `true` بس.** لو النتيجة `false` أو الفحص فشل، مفيش حفظ — عشان
/// أي غلطة ما تحبسش مستخدم ورا شاشة «فعّل الكود» من غير سبب. والفشل مش
/// بيوصل هنا أصلاً (`inviteActivated` بترجّع `null`).
class InviteStateCache {
  InviteStateCache._();

  static final InviteStateCache instance = InviteStateCache._();

  String _key(String uid) => 'invite_activated_v1_$uid'; // design-lint: ok

  /// `true` = آخر فحص ناجح قال إن الحساب مفعّل. `null` = مفيش نتيجة محفوظة.
  Future<bool?> load(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key(uid));
    } catch (_) {
      return null;
    }
  }

  /// بتحفظ النتيجة لما تكون `true` بس (شوف فوق).
  Future<void> save(String uid, bool activated) async {
    if (!activated) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key(uid), true);
    } catch (_) {
      // الكاش رفاهية: فشل الكتابة مش بيمنع التطبيق
    }
  }

  /// للخروج/تبديل الحساب في الاختبارات.
  Future<void> clear(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key(uid));
    } catch (e) {
      // الكاش بيتشال للتنظيف: فشله مش بيكسر حاجة، بس لازم يبان في اللوج
      // بدل ما يختفي — كاش قديم لحساب اتغيّر معناه حالة غلط بعدين.
      debugPrint('invite_state_cache.clear: $e');
    }
  }
}
