// ============================================================
//  مين يستقبل إشعار البوش لرسالة معيّنة
// ============================================================
//
// ده الكود اللي بيقرر المستلمين، مستخرج من `push/index.ts` عشان يتختبر
// لوحده. العيب اللي هو بيقفله (شكوى عبدالله ٣٠ ديسمبر): «إشعارات بتوصل
// لرسايلي أنا» — لو بعت رسالة من جهاز تاني أو من الويب، الجهاز التاني على
// نفس الحساب مايصلهوش إشعار لرسالة هو نفسه بعتها.
//
// قاعدتين، والاتنين لازم:
//  ١. **المرسل مايستقبلش إشعار على رسالته.** ده الأساس، وبيغطي كل أجهزته
//     (كل توكنات نفس `user_id`) مش الجهاز اللي بعت بس.
//  ٢. **المحادثة المكتومة مايوصلهاش إشعار.** الكتم على مستوى العضو، مش على
//     مستوى الرسالة.
//
// مفيش هنا استبعاد بـ`last_seen_at`: السكوت عن المحادثة المفتوحة بيحصل على
// الجهاز نفسه، عشان مايبقاش فيه نافذة ٣٠ ثانية تضيع فيها رسالة.
//
// ملف صافي (مفيش Deno.serve ولا شبكة) عشان يتختبر في
// `push_recipients_test.ts`.

export type ChatMemberRow = {
  user_id?: unknown;
  muted_until?: unknown;
};

/// وقت الكتم: `null` أو فاضي = مش مكتوم. تاريخ في المستقبل = مكتوم.
export function isMuted(mutedUntil: unknown, now: number): boolean {
  const raw = String(mutedUntil ?? "").trim();
  if (raw.length === 0) return false;
  const at = Date.parse(raw);
  // تاريخ مش مفهوم: بنعتبره مكتوم؟ لأ — إشعار زيادة أهون من إشعار ضايع.
  if (Number.isNaN(at)) return false;
  return at > now;
}

/// المستلمون النهائيون لإشعار رسالة.
///
/// بيرجّع `user_id` لكل عضو مش مكتوم ومش هو المرسل، من غير تكرار.
export function pushRecipients(
  members: unknown,
  senderId: string,
  now: number,
): string[] {
  const rows = Array.isArray(members) ? (members as ChatMemberRow[]) : [];
  const sender = String(senderId ?? "").trim();
  const out: string[] = [];
  const seen = new Set<string>();
  for (const row of rows) {
    const id = String(row?.user_id ?? "").trim();
    if (id.length === 0) continue;
    // شبكة أمان فوق استعلام `chat_members`: المرسل مايستقبلش إشعار على
    // رسالته، ولا لو الاستعلام اتغيّر بعدين بالغلط.
    if (id === sender) continue;
    if (isMuted(row?.muted_until, now)) continue;
    if (seen.has(id)) continue;
    seen.add(id);
    out.push(id);
  }
  return out;
}
