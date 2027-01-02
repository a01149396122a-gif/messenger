import '../../core/settings/notification_alerts.dart';
import '../app_settings.dart';

/// وضع التنبيه اللي بيتسجّل مع توكن الجهاز في `device_tokens.alert_mode`
/// (patch_215)، ودالة البوش بتترجمه لقناة إشعارات النظام على أندرويد.
///
/// ليه محتاجينه؟ الإشعار اللي بيرسمه النظام (Google Play Services) والتطبيق
/// مقفول بيتحكم فيه **قناة الإشعارات**، مش الإعدادات اللي التطبيق بيحسبها
/// وقت العرض. من غير الوضع ده، «صامت» و«مقفول» مكانوا بيأثروا على إشعار
/// النظام خالص: الإشعار كان بيرن وبيوصل رغم اختيار المستخدم.
///
/// **القاعدة هنا هي نفسها في السيرفر** (`supabase/functions/_shared/
/// push_alert_mode.ts`). أي تغيير في واحدة لازم يتغيّر في التانية —
/// `test/push_alert_mode_test.dart` بيقفل الاتنين على بعض.
enum PushAlertMode {
  /// صوت + اهتزاز + نافذة فوق الشاشة (قناة `messages_channel_v2`).
  loud,

  /// بيبان في الدرج من غير صوت (قناة `messages_channel_v2_silent`).
  silent,

  /// باهت: من غير نافذة فوق الشاشة (قناة `messages_channel_v2_quiet`).
  faded,

  /// مقفول: الجهاز مايتبعتلهوش إشعار خالص.
  off,
}

extension PushAlertModeWire on PushAlertMode {
  /// القيمة اللي بتتكتب في الداتابيز. أسماء ثابتة — مش `name` عشان ما
  /// تتغيّرش لو الـenum اتعادت تسميته.
  String get wire => switch (this) {
        PushAlertMode.loud => 'loud',
        PushAlertMode.silent => 'silent',
        PushAlertMode.faded => 'faded',
        PushAlertMode.off => 'off',
      };
}

/// وضع التنبيه من إعدادات المستخدم.
///
/// * «مقفول» → off، و«باهت» → faded، و«صامت» → silent.
/// * «صوت واهتزاز»: لو الصوت مقفول من إعدادات الجهاز يبقى silent — القناة
///   الافتراضية بصوت، فالسكوت مايتحقّقش بالاهتزاز بس. (اهتزاز من غير صوت
///   محتاج قناة رابعة، ودي مش مطلوبة دلوقتي؛ «صامت» أصدق من رنة غلط.)
PushAlertMode pushAlertModeFor({
  required NotificationAlert alert,
  required bool sound,
  required bool vibrate,
}) {
  switch (alert) {
    case NotificationAlert.off:
      return PushAlertMode.off;
    case NotificationAlert.faded:
      return PushAlertMode.faded;
    case NotificationAlert.silent:
      return PushAlertMode.silent;
    case NotificationAlert.loud:
      return sound ? PushAlertMode.loud : PushAlertMode.silent;
  }
}

/// الوضع الحالي على الجهاز ده (نوع «الرسايل» هو اللي بيحكم إشعار الرسايل).
///
/// بيقرا من الـstores المحمّلة، فمش بينتظر أي تحميل: التسجيل بيحصل بعد
/// الإقلاع والإعدادات بتبقى مقروءة.
PushAlertMode currentPushAlertMode() {
  final AppSettings settings = AppSettings.instance;
  return pushAlertModeFor(
    alert: NotificationAlertStore.instance.valueOf(NotificationKind.message),
    sound: settings.notificationSound.value,
    vibrate: settings.notificationVibrate.value,
  );
}
