// عنوان إشعار FCM — نفس القاعدة اللي في التطبيق
// (`lib/data/notifications/notification_identity.dart`).
//
// ليه ملف لوحده: ده الكود اللي بيبني العنوان اللي **Google Play Services**
// بيرسمه لما التطبيق مقفول — يعني المسار اللي عبدالله شافه وقال عليه «مش
// جايبه لي اصلا اسم المرسل زي وتساب». ملف صافي (مفيش Deno.serve ولا
// شبكة) عشان يتختبر في `notification_title_test.ts` بنفس المدخلات اللي
// التطبيق بيدّيها.
//
// القاعدة:
//  * فردية: اسم المرسل.
//  * جروب: «اسم الجروب · اسم المرسل».
//  * مفيش اسم مرسل: اسم الجروب، وإلا «رسالة جديدة».
//  * **مش اسم التطبيق، ومش فاضي أبدًا.**

export const FALLBACK_TITLE = "رسالة جديدة";

function clean(value: unknown): string {
  return String(value ?? "").trim();
}

export function buildPushTitle(input: {
  senderName?: unknown;
  chatTitle?: unknown;
  isGroup?: unknown;
}): string {
  const sender = clean(input.senderName);
  const chat = clean(input.chatTitle);
  // الحمولة بتبعت is_group كنص "1" (كل قيم FCM نصوص)، وبنقبل boolean كمان
  // عشان الاختبار والاستخدام المباشر.
  const group = input.isGroup === true || clean(input.isGroup) === "1" ||
    clean(input.isGroup).toLowerCase() === "true";

  if (sender.length === 0) {
    return chat.length === 0 ? FALLBACK_TITLE : chat;
  }
  if (group && chat.length > 0) return `${chat} · ${sender}`;
  return sender;
}
