// ============================================================
//  وضع التنبيه لكل جهاز → قناة إشعارات النظام
// ============================================================
//
// الإشعار اللي بيرسمه النظام (Google Play Services) والتطبيق مقفول بيتحكم
// فيه **قناة الإشعارات** على أندرويد ٨+، مش الإعدادات اللي التطبيق بيحسبها
// وقت العرض. قبل كده الدالة كانت بتبعت القناة الواحدة `messages_channel_v2`
// لكل الأجهزة، فإعدادات «صامت»/«مقفول» في التطبيق مكانت بتأثر على إشعار
// النظام خالص (شكوى عبدالله: الكتم/إقفال الصوت مش بيوقف الإشعار).
//
// الجهاز بيسجّل وضعه في `device_tokens.alert_mode` (patch_215)، والدالة هنا
// بتترجم الوضع لقناة، وبتتخطى الجهاز خالص لما الوضع «مقفول».
//
// ملف صافي (مفيش Deno.serve ولا شبكة) عشان يتختبر في
// `push_alert_mode_test.ts`.

/// القناة الافتراضية: صوت + اهتزاز + أهمية عالية. نفس اسم المانيفست
/// (`default_notification_channel_id`) و`LEGACY_CHANNEL_V2` في كوتلن.
export const CHANNEL_LOUD = "messages_channel_v2";

/// بدون صوت، بأهمية عادية: الإشعار بيبان في الدرج من غير رنة.
export const CHANNEL_SILENT = "messages_channel_v2_silent";

/// «باهت»: بأهمية منخفضة، من غير نافذة فوق الشاشة ولا صوت.
export const CHANNEL_QUIET = "messages_channel_v2_quiet";

export type AlertMode = "loud" | "silent" | "faded" | "off";

/// الوضع المسجّل للجهاز، أو `null` لو العميل قديم/لسه ما سجّلش.
///
/// أي قيمة مش معروفة بترجع `null` = «صوت»، مش خطأ: إشعار زيادة أهون من
/// إشعار ضايع، والعميل القديم لازم يفضل شغال.
export function normalizeAlertMode(raw: unknown): AlertMode | null {
  const value = String(raw ?? "").trim().toLowerCase();
  if (value === "loud" || value === "silent" || value === "faded" || value === "off") {
    return value;
  }
  return null;
}

/// الجهاز عايز إشعارات أصلًا؟ «مقفول» = لأ، ومفيش داعي نبعتله حاجة.
export function deviceWantsPush(raw: unknown): boolean {
  return normalizeAlertMode(raw) !== "off";
}

/// قناة الإشعار اللي الدالة هتبعت اسمها في حمولة FCM للجهاز ده.
///
/// `null` أو قيمة مش معروفة = القناة الافتراضية (نفس السلوك قبل patch_215).
export function alertChannelFor(raw: unknown): string {
  switch (normalizeAlertMode(raw)) {
    case "silent":
      return CHANNEL_SILENT;
    case "faded":
      return CHANNEL_QUIET;
    case "loud":
    case "off": // مش بيتبعت أصلًا؛ بنرجع الافتراضية لو اتنده غلط
    case null:
    default:
      return CHANNEL_LOUD;
  }
}
