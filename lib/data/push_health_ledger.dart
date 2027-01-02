import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

/// سجل أحداث مسار الإشعار: بيتكتب من المسار الحقيقي، والشاشة بتقراه.
///
/// ليه سجل مش «فحص»؟ لأن الطبقات اللي بتهم عبدالله مابتحصلش غير لما رسالة
/// حقيقية تيجي: معالج الخلفية بيتنادى والتطبيق مقفول، الدوسة بتحصل، الرد
/// السريع بيتبعت. مفيش طريقة نعرف إنهم شغالين غير إننا نسجّل آخر مرة حصلوا
/// فعلًا. أي طبقة مالهاش صف = «مش مقاس»، مش «تمام».
///
/// التخزين `SharedPreferences` عن قصد: الـisolate الخلفي (FCM) بيشتغل في
/// عملية منفصلة ومفيش فيه حالة في الذاكرة، فالسجل لازم يبقى على الجهاز.
class PushHealthLedger {
  PushHealthLedger._();

  static final PushHealthLedger instance = PushHealthLedger._();

  static const String _bgAtKey = 'push_health_bg_at_v1';
  static const String _openAtKey = 'push_health_open_at_v1';
  static const String _openOkKey = 'push_health_open_ok_v1';
  static const String _replyAtKey = 'push_health_reply_at_v1';
  static const String _replyOkKey = 'push_health_reply_ok_v1';

  /// معالج الخلفية اشتغل فعلًا (التطبيق مقفول أو في الخلفية).
  Future<void> recordBackgroundRun() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_bgAtKey, DateTime.now().millisecondsSinceEpoch);
    } catch (error) {
      // سجل تشخيصي: فشله مش فشل الإشعار.
      debugPrint('[push-health] bg: $error');
    }
  }

  /// نتيجة آخر دوسة على إشعار: وصلت للمحادثة ولا لأ.
  Future<void> recordOpen({required bool reached}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_openAtKey, DateTime.now().millisecondsSinceEpoch);
      await prefs.setBool(_openOkKey, reached);
    } catch (error) {
      debugPrint('[push-health] open: $error');
    }
  }

  /// نتيجة آخر رد سريع من الإشعار: اتبعت ولا فشل.
  Future<void> recordReply({required bool ok}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_replyAtKey, DateTime.now().millisecondsSinceEpoch);
      await prefs.setBool(_replyOkKey, ok);
    } catch (error) {
      debugPrint('[push-health] reply: $error');
    }
  }

  /// اللي اتسجل لحد دلوقتي. اللي مالهوش صف بيرجع null.
  Future<PushLedgerSnapshot> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return PushLedgerSnapshot(
        backgroundRunAt: _time(prefs.getInt(_bgAtKey)),
        lastOpenAt: _time(prefs.getInt(_openAtKey)),
        lastOpenReached: prefs.getBool(_openOkKey),
        lastReplyAt: _time(prefs.getInt(_replyAtKey)),
        lastReplyOk: prefs.getBool(_replyOkKey),
      );
    } catch (error) {
      debugPrint('[push-health] read: $error');
      return const PushLedgerSnapshot();
    }
  }

  static DateTime? _time(int? ms) =>
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);

  /// مسح السجل — للتستات ولما الحساب يتغيّر.
  @visibleForTesting
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_bgAtKey);
    await prefs.remove(_openAtKey);
    await prefs.remove(_openOkKey);
    await prefs.remove(_replyAtKey);
    await prefs.remove(_replyOkKey);
  }
}

class PushLedgerSnapshot {
  const PushLedgerSnapshot({
    this.backgroundRunAt,
    this.lastOpenAt,
    this.lastOpenReached,
    this.lastReplyAt,
    this.lastReplyOk,
  });

  final DateTime? backgroundRunAt;
  final DateTime? lastOpenAt;
  final bool? lastOpenReached;
  final DateTime? lastReplyAt;
  final bool? lastReplyOk;
}
