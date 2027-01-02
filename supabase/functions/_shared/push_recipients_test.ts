// اختبار مستلمي إشعار البوش.
//
// التشغيل: deno test supabase/functions/_shared/push_recipients_test.ts
//
// بيقفل عيب عبدالله (٣٠ ديسمبر): «إشعارات بتوصل لرسايلي أنا».

import {
  isMuted,
  pushRecipients,
  type ChatMemberRow,
} from "./push_recipients.ts";

function assertEquals(actual: unknown, expected: unknown, msg?: string) {
  const a = JSON.stringify(actual);
  const b = JSON.stringify(expected);
  if (a !== b) {
    throw new Error(`${msg ?? "قيمة غير متوقعة"}: متوقع ${b} وطلع ${a}`);
  }
}

const NOW = Date.parse("2027-01-02T15:00:00Z");
const SENDER = "11111111-1111-1111-1111-111111111111";
const ME = "22222222-2222-2222-2222-222222222222";
const OTHER = "33333333-3333-3333-3333-333333333333";

Deno.test("المرسل مايستقبلش إشعار على رسالته", () => {
  const members: ChatMemberRow[] = [
    { user_id: SENDER, muted_until: null },
    { user_id: OTHER, muted_until: null },
  ];
  assertEquals(pushRecipients(members, SENDER, NOW), [OTHER]);
});

Deno.test("رسالة بعتها من جهاز تاني: نفس الحساب = مفيش إشعار", () => {
  // العضو المرسل هو نفس المستخدم اللي عنده توكنات كتير — الاستبعاد
  // بالـuser_id، مش بالجهاز.
  const members: ChatMemberRow[] = [{ user_id: ME, muted_until: null }];
  assertEquals(pushRecipients(members, ME, NOW), []);
});

Deno.test("المحادثة المكتومة مايوصلهاش إشعار، وغير المكتومة يوصلها", () => {
  const members: ChatMemberRow[] = [
    { user_id: ME, muted_until: "2027-01-02T20:00:00Z" }, // لسه مكتوم
    { user_id: OTHER, muted_until: null },
  ];
  assertEquals(pushRecipients(members, SENDER, NOW), [OTHER]);
});

Deno.test("الكتم اللي انتهى مايمنعش الإشعار", () => {
  const members: ChatMemberRow[] = [
    { user_id: ME, muted_until: "2027-01-02T14:00:00Z" },
  ];
  assertEquals(pushRecipients(members, SENDER, NOW), [ME]);
});

Deno.test("مفيش تكرار ومفيش معرّفات فاضية", () => {
  const members: ChatMemberRow[] = [
    { user_id: ME },
    { user_id: ME },
    { user_id: "   " },
    { user_id: null },
    { user_id: OTHER },
  ];
  assertEquals(pushRecipients(members, SENDER, NOW), [ME, OTHER]);
});

Deno.test("مفيش أعضاء أو مدخل بايظ: قايمة فاضية مش استثناء", () => {
  assertEquals(pushRecipients(null, SENDER, NOW), []);
  assertEquals(pushRecipients(undefined, SENDER, NOW), []);
  assertEquals(pushRecipients("not-an-array", SENDER, NOW), []);
  assertEquals(pushRecipients([], SENDER, NOW), []);
});

Deno.test("كله مكتوم أو كله المرسل: مفيش مستلمين", () => {
  assertEquals(
    pushRecipients(
      [
        { user_id: SENDER, muted_until: null },
        { user_id: ME, muted_until: "2027-02-01T00:00:00Z" },
      ],
      SENDER,
      NOW,
    ),
    [],
  );
});

Deno.test("isMuted: فاضي = مش مكتوم، تاريخ بايظ = مش مكتوم", () => {
  if (isMuted(null, NOW) !== false) throw new Error("null اتقرأ مكتوم");
  if (isMuted("", NOW) !== false) throw new Error("فاضي اتقرأ مكتوم");
  if (isMuted("مش تاريخ", NOW) !== false) throw new Error("تاريخ بايظ اتقرأ مكتوم");
  if (isMuted("2027-01-02T20:00:00Z", NOW) !== true) throw new Error("كتم مستقبلي اتقرأ مش مكتوم");
  if (isMuted("2027-01-02T14:00:00Z", NOW) !== false) throw new Error("كتم منتهي اتقرأ مكتوم");
});
