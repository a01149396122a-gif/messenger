import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models/message.dart';
import 'sync_limits.dart';
import 'wall_clock.dart';

/// كاش محلي بسيط لآخر الرسائل، عشان الشات يفتح فورًا بدون نت.
///
/// المفاتيح مربوطة بالمستخدم الحالي: من غير كده، حساب تاني بيدخل على نفس
/// الجهاز بيشوف كاش الأول — وده تسريب مش مجرد خلل عرض.
///
/// كمان بنحفظ [revision] لكل محادثة: من غيره، أي شات متخزّن كان بيعيد تنزيل
/// تاريخ المحادثة كله عند الفتح (السحب بيعتمد على revision مش على seq).
class LocalMessageStore {
  static const int maxPerChat = kMaxHeldMessages;

  /// بيحدده app.dart عند تسجيل الدخول، وبيتشال عند الخروج.
  static String? currentUser;

  static String get _scope => currentUser ?? 'anon';

  String _key(String chatId) => 'msgs_v2_${_scope}_$chatId';
  String _revKey(String chatId) => 'rev_v1_${_scope}_$chatId';

  Future<List<ChatMessage>> load(String chatId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(chatId));
    if (raw == null || raw.isEmpty) return <ChatMessage>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <ChatMessage>[];
      final list = <ChatMessage>[];
      for (final item in decoded) {
        if (item is Map) {
          list.add(ChatMessage.fromMap(Map<String, dynamic>.from(item)));
        }
      }
      list.sort((a, b) => a.seq.compareTo(b.seq));
      // رسائل المحادثة المختفية اللي عدّى وقتها ما تظهرش حتى من الكاش:
      // السيرفر مسحها أصلًا، وظهورها من الجهاز معناه إن جهاز كان offline
      // وقت الانتهاء.
      final now = WallClock.now();
      list.removeWhere((m) => m.isExpiredAt(now));
      return list;
    } catch (_) {
      return <ChatMessage>[];
    }
  }

  Future<void> save(String chatId, List<ChatMessage> messages) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = messages.length > maxPerChat
        ? messages.sublist(messages.length - maxPerChat)
        : messages;
    final raw = jsonEncode(trimmed.map((m) => m.toLocalJson()).toList());
    await prefs.setString(_key(chatId), raw);
  }

  /// أعلى revision محفوظ للمحادثة — بيتبعت لـ watchMessages عشان
  /// السحب يبدأ من بعده بدل ما يعيد تنزيل كل حاجة من الأول.
  Future<int> loadRevision(String chatId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_revKey(chatId)) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> saveRevision(String chatId, int revision) async {
    if (revision <= 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = prefs.getInt(_revKey(chatId)) ?? 0;
      if (revision <= current) return;
      await prefs.setInt(_revKey(chatId), revision);
    } catch (_) {
      // الكاش مش حرج — أسوأ حالة إننا نسحب صفحة زيادة
    }
  }

  Future<void> clear(String chatId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(chatId));
    await prefs.remove(_revKey(chatId));
  }

  /// وقت تسجيل الخروج: كل كاش كل المستخدمين على الجهاز ده بيتشال.
  static Future<void> clearAllUsers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs
          .getKeys()
          .where((k) => k.startsWith('msgs_v2_') || k.startsWith('rev_v1_'))
          .toList();
      for (final key in keys) {
        await prefs.remove(key);
      }
    } catch (_) {
      // مفيش حاجة تتشال
    }
  }
}
