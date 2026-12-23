import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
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

  /// للتجربة: بيتستبدل بدالة بتتأخر في الرد عشان نتأكد إن تغيير المستخدم
  /// في نص الطلب مش بيكتب (أو بيقرا) في مكان حساب تاني.
  @visibleForTesting
  static Future<SharedPreferences> Function() debugPrefs =
      SharedPreferences.getInstance;

  String _key(String chatId) => 'msgs_v2_${_scope}_$chatId';
  String _revKey(String chatId) => 'rev_v1_${_scope}_$chatId';

  Future<List<ChatMessage>> load(String chatId) async {
    // المفتاح والنطاق بيتحسبوا قبل الـawait: `getInstance` ممكن تاخد وقت،
    // ولو المستخدم سجّل خروج (أو حساب تاني دخل) في النص، الحساب بعد
    // الـawait كان بيقرا مفتاح حساب تاني — أو بيرجّع كاش حساب تاني.
    final key = _key(chatId);
    final scope = _scope;
    try {
      // قراءة التخزين نفسها ممكن تفشل (منصة مش مدعومة، تهيئة لسه ما
      // خلصتش): فشلها معناها «مفيش كاش»، مش استثناء في وش فتح الشات.
      final prefs = await debugPrefs();
      if (scope != _scope) return <ChatMessage>[];
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return <ChatMessage>[];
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

  /// بترجّع `true` لو الرسايل اتكتبت فعلًا.
  ///
  /// الفشل مش استثناء: الكاش مش حرج، بس اللي بيعتمد عليه (حفظ الـrevision)
  /// لازم يعرف إن الرسايل ما اتخزّنتش — من غير كده الـrevision بيتكتب
  /// والمزامنة بتتخطّى رسايل مش موجودة على القرص.
  Future<bool> save(String chatId, List<ChatMessage> messages) async {
    final key = _key(chatId);
    final scope = _scope;
    try {
      final prefs = await debugPrefs();
      // المستخدم اتغير في نص الطلب: الكتابة دي بقت في المكان الغلط.
      if (scope != _scope) return false;
      final trimmed = messages.length > maxPerChat
          ? messages.sublist(messages.length - maxPerChat)
          : messages;
      final raw = jsonEncode(trimmed.map((m) => m.toLocalJson()).toList());
      return await prefs.setString(key, raw);
    } catch (_) {
      return false;
    }
  }

  /// أعلى revision محفوظ للمحادثة — بيتبعت لـ watchMessages عشان
  /// السحب يبدأ من بعده بدل ما يعيد تنزيل كل حاجة من الأول.
  Future<int> loadRevision(String chatId) async {
    try {
      final key = _revKey(chatId);
      final scope = _scope;
      final prefs = await debugPrefs();
      if (scope != _scope) return 0;
      return prefs.getInt(key) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> saveRevision(String chatId, int revision) async {
    if (revision <= 0) return;
    try {
      final key = _revKey(chatId);
      final scope = _scope;
      final prefs = await debugPrefs();
      if (scope != _scope) return;
      final current = prefs.getInt(key) ?? 0;
      if (revision <= current) return;
      await prefs.setInt(key, revision);
    } catch (_) {
      // الكاش مش حرج — أسوأ حالة إننا نسحب صفحة زيادة
    }
  }

  Future<void> clear(String chatId) async {
    final key = _key(chatId);
    final revKey = _revKey(chatId);
    final scope = _scope;
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return;
      await prefs.remove(key);
      await prefs.remove(revKey);
    } catch (_) {
      // المسح فشل (تخزين مش متاح): مفيش حاجة في اليد، وده مش سبب يفشّل
      // اللي بينادي (تسجيل خروج، حذف محادثة).
    }
  }

  /// وقت تسجيل الخروج: كل كاش كل المستخدمين على الجهاز ده بيتشال.
  static Future<void> clearAllUsers() async {
    try {
      final prefs = await debugPrefs();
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
