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

  String _key(String uid) => 'chat_list_cache_v1_$uid'; // design-lint: ok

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
