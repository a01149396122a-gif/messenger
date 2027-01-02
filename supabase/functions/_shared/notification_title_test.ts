// اختبار عنوان إشعار FCM. نفس الحالات اللي في
// `test/notification_identity_test.dart` — الاتنين لازم يتفقوا، لأن واحد
// بيبني عنوان الإشعار اللي النظام بيرسمه (التطبيق مقفول) والتاني بيبني
// عنوان الإشعار اللي التطبيق بيرسمه بنفسه.
//
// التشغيل: deno test supabase/functions/_shared/notification_title_test.ts

import {
  buildPushTitle,
  FALLBACK_TITLE,
} from "./notification_title.ts";

function assertEquals(actual: unknown, expected: unknown, msg?: string) {
  if (actual !== expected) {
    throw new Error(`${msg ?? "قيمة غير متوقعة"}: متوقع ${JSON.stringify(expected)} وطلع ${JSON.stringify(actual)}`);
  }
}

Deno.test("فردية: اسم المرسل لوحده", () => {
  assertEquals(
    buildPushTitle({ senderName: "أحمد", chatTitle: "أحمد", isGroup: "0" }),
    "أحمد",
  );
});

Deno.test("جروب: اسم الجروب · اسم المرسل", () => {
  assertEquals(
    buildPushTitle({ senderName: "أحمد", chatTitle: "العيلة", isGroup: "1" }),
    "العيلة · أحمد",
  );
});

Deno.test("جروب من غير عنوان: اسم المرسل", () => {
  assertEquals(
    buildPushTitle({ senderName: "أحمد", chatTitle: "", isGroup: "1" }),
    "أحمد",
  );
});

Deno.test("مفيش اسم مرسل: اسم المحادثة", () => {
  assertEquals(buildPushTitle({ chatTitle: "العيلة", isGroup: "1" }), "العيلة");
  assertEquals(buildPushTitle({ chatTitle: "سارة" }), "سارة");
});

Deno.test("مفيش أي حاجة: «رسالة جديدة» مش فاضي ومش Kokly", () => {
  const title = buildPushTitle({});
  assertEquals(title, FALLBACK_TITLE);
  if (title.trim().length === 0) throw new Error("العنوان فاضي");
  if (title === "Kokly") throw new Error("العنوان اسم التطبيق");
});

Deno.test("مسافات زيادة بتتشال", () => {
  assertEquals(buildPushTitle({ senderName: "  أحمد  " }), "أحمد");
  assertEquals(
    buildPushTitle({ senderName: " أحمد ", chatTitle: " العيلة ", isGroup: true }),
    "العيلة · أحمد",
  );
});

Deno.test("is_group بيكوم كنص أو boolean", () => {
  assertEquals(
    buildPushTitle({ senderName: "أ", chatTitle: "ج", isGroup: "1" }),
    "ج · أ",
  );
  assertEquals(
    buildPushTitle({ senderName: "أ", chatTitle: "ج", isGroup: true }),
    "ج · أ",
  );
  assertEquals(
    buildPushTitle({ senderName: "أ", chatTitle: "ج", isGroup: "0" }),
    "أ",
  );
});
