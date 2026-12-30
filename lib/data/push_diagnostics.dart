import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_settings.dart';
import '../design/numerals.dart';

/// قياس «السيرفر بعت → الجهاز استقبل».
///
/// ليه؟ الإشعار ممكن يتأخر لأسباب مالهاش علاقة بالتطبيق (FCM، خدمات جوجل
/// بلاي، قيود البطارية عند الشركات زي XOS). الرقم ده بيخلي التأخير مقاس
/// مش محسوس: السيرفر بيحط `sent_at` في الحمولة، وهنا بنطرح.
///
/// التكلفة: رقم واحد لكل إشعار، ومفيش أي طلب شبكة. مقفول افتراضيًا
/// (AppSettings.pushDiagnostics) — بيتفتح من إعدادات الإشعارات.
class PushDiagnostics {
  PushDiagnostics._();

  static final PushDiagnostics instance = PushDiagnostics._();

  static const String _gapKey = 'push_gap_ms_v1';
  static const String _atKey = 'push_at_v1';

  /// آخر تأخير بالمللي ثانية (null = مفيش قياس لسه).
  final ValueNotifier<int?> lastGapMs = ValueNotifier<int?>(null);

  /// وقت آخر إشعار وصل (epoch ms).
  final ValueNotifier<int?> lastAtMs = ValueNotifier<int?>(null);

  /// عدّاد بلاغات التسليم من الـisolate الخلفي.
  ///
  /// البلاغ best-effort، والفشل بيتبلع — فمن غير العدّاد ده مستحيل نعرف
  /// إن الجلسة مش متاحة في الخلفية وإن العلامة بتفضل ✓ واحدة عند الناس.
  static const String _deliveryOkKey = 'delivery_report_ok_v1';
  static const String _deliveryFailKey = 'delivery_report_fail_v1';

  final ValueNotifier<int> deliveryOk = ValueNotifier<int>(0);
  final ValueNotifier<int> deliveryFail = ValueNotifier<int>(0);

  Future<void> recordDelivery({required bool ok, String? detail}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = ok ? _deliveryOkKey : _deliveryFailKey;
      final next = (prefs.getInt(key) ?? 0) + 1;
      await prefs.setInt(key, next);
      (ok ? deliveryOk : deliveryFail).value = next;
      if (!ok) debugPrint('delivery_report_failed: ${detail ?? 'unknown'}');
    } catch (_) {
      // عدّاد تشخيصي: فشله مش فشل.
    }
  }

  /// بيتنادى من مسار FCM (في المقدمة أو من الـisolate الخلفي).
  Future<void> record(Map<String, dynamic> data) async {
    if (!AppSettings.instance.pushDiagnostics.value) return;
    final raw = data['sent_at'];
    final sentAt = raw is String ? DateTime.tryParse(raw) : null;
    if (sentAt == null) return;
    final gap = DateTime.now().toUtc().difference(sentAt.toUtc()).inMilliseconds;
    // أرقام سالبة أو قديمة قوي مش قياس: ساعة الجهاز أو رسالة قديمة.
    if (gap < -2000 || gap > 30 * 60 * 1000) return;
    lastGapMs.value = gap;
    lastAtMs.value = DateTime.now().millisecondsSinceEpoch;
    debugPrint('[push] server->device ${gap}ms chat=${data['chat_id']}');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_gapKey, gap);
      await prefs.setInt(_atKey, lastAtMs.value!);
    } catch (_) {
      // الرقم في الذاكرة كفاية للجلسة
    }
  }

  /// بيتنادى من شاشة الإعدادات عشان تعرض آخر قياس محفوظ.
  Future<void> loadLast() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      lastGapMs.value = prefs.getInt(_gapKey);
      lastAtMs.value = prefs.getInt(_atKey);
    } catch (_) {
      // تجاهل
    }
  }

  /// نص عربي قصير للعرض: «١.٢ ثانية» أو «٨٤٠ مللي».
  static String describe(int gapMs) {
    if (gapMs < 1000) return '${Ar.number(gapMs)} مللي ثانية';
    final seconds = gapMs / 1000;
    return '${Ar.digits(seconds.toStringAsFixed(seconds < 10 ? 1 : 0))} ثانية';
  }
}
