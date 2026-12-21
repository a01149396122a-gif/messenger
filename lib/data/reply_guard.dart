import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// حارس الرد اللي بيتبعت من الإشعار.
///
/// المشكلة: الرد بيتبعت من isolate لوحده، وممكن يوصل نفس الأكشن مرتين
/// (دوسة مكررة، أو النظام بيعيد الـ broadcast). وكمان الرد ممكن يتبعت
/// والسيرفر يستقبله لكن الرد ما يرجعش (النت قطع في اللحظة الغلط).
///
/// الحل من ناحيتين:
/// 1) [clientMsgIdFor] بيولّد نفس الـ client_msg_id من نفس (المحادثة +
///    نص الرد + الرسالة اللي بيرد عليها). السيرفر عنده فهرس فريد عليه،
///    فإعادة الإرسال بنفس الـ id مش بتخزّن رسالة تانية أبدًا.
/// 2) [claim] بيسجّل إن الرد ده اتبعت خلاص، فالدوسة التانية بتتجاهل من
///    غير ما تلمس الشبكة أصلاً.
class ReplyGuard {
  ReplyGuard._();

  static const String _key = 'notif_reply_sent_v1'; // design-lint: ok

  /// مدة الاعتبار: نفس الرد في خلال المدة دي = دوسة مكررة، مش رسالة جديدة
  /// المستخدم قصد يبعتها تاني.
  static const Duration window = Duration(minutes: 10);

  static String fingerprint({
    required String chatId,
    required String text,
    String? anchor,
  }) {
    final input = '$chatId\u0000${anchor ?? ''}\u0000${text.trim()}';
    return sha1.convert(utf8.encode(input)).toString();
  }

  /// uuid v4 الشكل من الـ fingerprint: السيرفر عموده uuid، فلازم يبقى
  /// uuid سليم، ونفس الـ fingerprint لازم يطلع نفس الـ uuid في كل مرة.
  static String clientMsgIdFor(String fingerprint) {
    final chars = fingerprint.substring(0, 32).split('');
    chars[12] = '5';
    final variant = (int.parse(chars[16], radix: 16) & 0x3) | 0x8;
    chars[16] = variant.toRadixString(16);
    final hex = chars.join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }

  static Future<Map<String, int>> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return <String, int>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, int>{};
      return <String, int>{
        for (final entry in decoded.entries)
          if (entry.value is num) entry.key.toString(): (entry.value as num).toInt(),
      };
    } catch (_) {
      return <String, int>{};
    }
  }

  static Future<void> _save(Map<String, int> marks) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(marks));
    } catch (_) {
      // لو الحفظ فشل، الحماية الحقيقية (client_msg_id) لسه شغالة
    }
  }

  /// true لو إحنا أول مرة نبعت الرد ده. false لو دوسة مكررة.
  static Future<bool> claim(String fingerprint, {DateTime? now}) async {
    final marks = await _load();
    final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final previous = marks[fingerprint];
    if (previous != null && stamp - previous < window.inMilliseconds) {
      return false;
    }
    marks[fingerprint] = stamp;
    // مفيش داعي نسيب السجل يكبر: بنمسح اللي عدّى المدة.
    marks.removeWhere(
      (_, value) => stamp - value >= window.inMilliseconds,
    );
    await _save(marks);
    return true;
  }

  /// لو الإرسال فشل فعلاً (مش تكرار)، بنفك الحجز عشان المحاولة الجاية
  /// تشتغل. الـ client_msg_id ثابت، فمفيش خطر تكرار على السيرفر.
  static Future<void> release(String fingerprint) async {
    final marks = await _load();
    if (marks.remove(fingerprint) != null) await _save(marks);
  }
}
