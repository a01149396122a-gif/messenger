import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models/message.dart';

/// كاش محلي بسيط لآخر الرسائل، عشان الشات يفتح فورًا بدون نت.
/// (Supabase مش بيحتفظ بكاش أوفلاين زي Firebase، فده اللي بيغطي النقطة دي)
class LocalMessageStore {
  static const int maxPerChat = 100;

  String _key(String chatId) => 'msgs_v1_$chatId';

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

  Future<void> clear(String chatId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(chatId));
  }
}
