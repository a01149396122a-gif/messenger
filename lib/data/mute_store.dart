import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// كتم المحادثات محفوظ على الجهاز.
///
/// ليه مش من الذاكرة بس؟ الإشعار بيطلع كمان من isolate تاني (البوش والتطبيق
/// مقفول)، ومفيش فيه قايمة المحادثات اللي الواجهة محمّلاها. من غير الكاش
/// ده، المحادثة المكتومة هتفضل ترنّ من مسار البوش.
class MuteStore {
  MuteStore._();

  static const String _key = 'muted_chats_v1'; // design-lint: ok

  static Future<Map<String, DateTime>> load({DateTime? now}) async {
    final stamp = now ?? DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      // الكتم ممكن يكون اتكتب من محرك تاني (الرد/الكتم من الإشعار).
      // كاش الـ prefs لكل isolate لوحده، فبنقرا النسخة الحقيقية.
      try {
        await prefs.reload();
      } catch (_) {}
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return <String, DateTime>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, DateTime>{};
      final result = <String, DateTime>{};
      for (final entry in decoded.entries) {
        final until = DateTime.tryParse('${entry.value}');
        if (until != null && until.isAfter(stamp)) {
          result[entry.key.toString()] = until;
        }
      }
      return result;
    } catch (_) {
      return <String, DateTime>{};
    }
  }

  static Future<bool> isMuted(String chatId, {DateTime? now}) async {
    final muted = await load(now: now);
    return muted.containsKey(chatId);
  }

  static Future<void> replaceAll(Map<String, DateTime> muted) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        jsonEncode(<String, String>{
          for (final entry in muted.entries) entry.key: entry.value.toIso8601String(),
        }),
      );
    } catch (_) {
      // الكاش مش حرج
    }
  }

  static Future<void> mute(String chatId, DateTime until) async {
    final muted = await load();
    muted[chatId] = until;
    await replaceAll(muted);
  }

  static Future<void> unmute(String chatId) async {
    final muted = await load();
    if (muted.remove(chatId) != null) await replaceAll(muted);
  }
}
