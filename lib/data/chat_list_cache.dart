import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models/chat_summary.dart';

/// آخر نسخة من قايمة المحادثات، محفوظة على الجهاز.
///
/// ليه: من غيرها فتح التطبيق والنت مقطوع كان بيوقّف على شاشة خطأ فاضية،
/// والمستخدم مش قادر يوصل للرسايل المستنية اللي في الطابور أصلًا. بكاش
/// القايمة بيفتح على محادثاته، يفتح الشات، ويشوف رسالته المستنية.
class ChatListCache {
  ChatListCache._();

  static final ChatListCache instance = ChatListCache._();

  static const String _keyPrefix = 'chat_list_cache_v1_'; // design-lint: ok

  String _key(String uid) => '$_keyPrefix$uid';

  Future<void> save(String uid, List<ChatSummary> chats) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key(uid),
        jsonEncode(chats.map((c) => c.toMap()).toList()),
      );
    } catch (_) {
      // الكاش رفاهية: فشل الكتابة مش بيمنع القايمة
    }
  }

  /// وقت تسجيل الخروج: كاش القايمة بتاع المستخدم ده بيتشال.
  ///
  /// من غيره، حساب تاني بيدخل على نفس الجهاز بيفتح على قايمة محادثات
  /// حساب الأول (أسماء وصور وأرقام) قبل ما السيرفر يرد.
  Future<void> clear(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key(uid));
    } catch (_) {
      // الكاش رفاهية: فشل المسح مش بيمنع الخروج
    }
  }

  /// بيمسح كاش قايمة المحادثات لكل المستخدمين على الجهاز.
  Future<void> clearAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs
          .getKeys()
          .where((k) => k.startsWith(_keyPrefix))
          .toList();
      for (final key in keys) {
        await prefs.remove(key);
      }
    } catch (_) {
      // مفيش حاجة تتشال
    }
  }

  Future<List<ChatSummary>> load(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(uid));
      if (raw == null || raw.isEmpty) return const <ChatSummary>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <ChatSummary>[];
      return decoded
          .whereType<Map>()
          .map((m) => ChatSummary.fromMap(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return const <ChatSummary>[];
    }
  }
}
