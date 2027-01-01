import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// عدّاد الرسايل اللي معروضة في إشعار كل محادثة.
///
/// ليه متخزّن على الجهاز ومش في الذاكرة؟ لأن الإشعار بيفضل في الدرج بعد ما
/// العملية تتقفل (التطبيق بيتقفل، أو أندرويد بيقفلها). العدّاد في الذاكرة كان
/// بيرجع واحد أول إشعار بعد الفتح والدرج فيه خمسة — يعني الرقم اللي المستخدم
/// شايفه غلط، والملخّص كمان.
///
/// العدّاد بيتنضّف في تلات حالات: المستخدم فتح المحادثة (الإشعار بيتشال)،
/// الإشعار بقى مش موجود في الدرج (اتمسح بالإيد)، أو خرج من الحساب.
class NotificationCounts {
  NotificationCounts._();

  static final NotificationCounts instance = NotificationCounts._();

  static const String _key = 'notif_counts_v1';

  Map<String, int>? _cache;

  Future<Map<String, int>> _load() async {
    final cached = _cache;
    if (cached != null) return cached;
    var counts = <String, int>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      // قراءة من القرص قبل الاستخدام: العدّادات بتتعدّل من isolate الخلفية
      // كمان، ونسخة الذاكرة القديمة كانت بتمسح تعديلاته أول ما الواجهة
      // تكتب (نفس اللي `NotifiedLog` بيعمله).
      await prefs.reload();
      final raw = prefs.getString(_key);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((key, value) {
            if (key is! String) return;
            final count = value is int ? value : int.tryParse('$value');
            if (count != null && count > 0) counts[key] = count;
          });
        }
      }
    } catch (_) {
      counts = <String, int>{};
    }
    _cache = counts;
    return counts;
  }

  /// عدّاد المحادثة الحالي (صفر = مفيش إشعار معروض ليها).
  Future<int> valueFor(String chatId) async => (await _load())[chatId] ?? 0;

  /// بيزيد العدّاد واحد ويرجّع الجديد — ده الرقم اللي بيتحط على الإشعار
  /// (number) واللي بيتجمع في الملخّص.
  Future<int> bump(String chatId) async {
    final counts = await _load();
    final next = (counts[chatId] ?? 0) + 1;
    counts[chatId] = next;
    await _save(counts);
    return next;
  }

  /// العرض نفسه فشل بعد ما زوّدنا: بنرجّع الرقم زي ما كان عشان ما يفضلش
  /// عدّاد مكلّم على إشعار مش موجود.
  Future<void> undoBump(String chatId) async {
    final counts = await _load();
    final current = counts[chatId] ?? 0;
    if (current <= 0) return;
    if (current == 1) {
      counts.remove(chatId);
    } else {
      counts[chatId] = current - 1;
    }
    await _save(counts);
  }

  Future<void> clearFor(String chatId) async {
    final counts = await _load();
    if (counts.remove(chatId) != null) await _save(counts);
  }

  /// بيسيب المحادثات اللي لسه ليها إشعار في الدرج بس.
  Future<void> retainOnly(Set<String> chatIds) async {
    final counts = await _load();
    final before = counts.length;
    counts.removeWhere((chatId, _) => !chatIds.contains(chatId));
    if (counts.length != before) await _save(counts);
  }

  /// نسخة من الأرقام الحالية — للقراءة بس.
  Future<Map<String, int>> snapshot() async =>
      Map<String, int>.from(await _load());

  /// خروج من الحساب: الإشعارات بتتشال والأرقام بتتصفّر.
  Future<void> clear() async {
    _cache = <String, int>{};
    await _save(_cache!);
  }

  Future<void> _save(Map<String, int> counts) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(counts));
    } catch (_) {
      // لو الحفظ فشل، اللي في الذاكرة لسه شغال للجلسة دي
    }
  }
}
