// اختبار وضع التنبيه لكل جهاز.
//
// التشغيل: deno test supabase/functions/_shared/push_alert_mode_test.ts
//
// بيقفل عيب «إعدادات الإشعارات مش بتوقف/بتصوّت إشعار النظام» (شكوى عبدالله).

import {
  alertChannelFor,
  CHANNEL_LOUD,
  CHANNEL_QUIET,
  CHANNEL_SILENT,
  deviceWantsPush,
  normalizeAlertMode,
} from "./push_alert_mode.ts";

function assertEquals(actual: unknown, expected: unknown, msg?: string) {
  if (actual !== expected) {
    throw new Error(
      `${msg ?? "قيمة غير متوقعة"}: متوقع ${JSON.stringify(expected)} وطلع ${JSON.stringify(actual)}`,
    );
  }
}

Deno.test("«مقفول»: الجهاز مش هيتبعتله إشعار خالص", () => {
  assertEquals(deviceWantsPush("off"), false);
});

Deno.test("«صوت» و«صامت» و«باهت»: الإشعار بيوصل", () => {
  for (const mode of ["loud", "silent", "faded"]) {
    assertEquals(deviceWantsPush(mode), true, `الوضع ${mode} اتقرأ مقفول`);
  }
});

Deno.test("الوضع بيتترجم لقناة أندرويد الصح", () => {
  assertEquals(alertChannelFor("loud"), CHANNEL_LOUD);
  assertEquals(alertChannelFor("silent"), CHANNEL_SILENT);
  assertEquals(alertChannelFor("faded"), CHANNEL_QUIET);
});

Deno.test("جهاز لسه ما سجّلش وضعه (عميل قديم): القناة الافتراضية", () => {
  assertEquals(alertChannelFor(null), CHANNEL_LOUD);
  assertEquals(alertChannelFor(undefined), CHANNEL_LOUD);
  assertEquals(alertChannelFor(""), CHANNEL_LOUD);
});

Deno.test("قيمة مش معروفة ما توقفش الإشعارات: افتراضي", () => {
  assertEquals(normalizeAlertMode("LOUD"), "loud");
  assertEquals(normalizeAlertMode("  silent "), "silent");
  assertEquals(normalizeAlertMode("صامت"), null);
  assertEquals(normalizeAlertMode("nonsense"), null);
  assertEquals(alertChannelFor("nonsense"), CHANNEL_LOUD);
  // قيمة بايظة ما تعتبرش «مقفول»: إشعار زيادة أهون من إشعار ضايع
  assertEquals(deviceWantsPush("nonsense"), true);
});

Deno.test("«off» ما بيعملش قناة صامتة بالغلط لو اتنادى", () => {
  // الفلترة بتحصل قبل الإرسال، بس لو حصل نداء غلط مايبعتش لقناة «باهت»
  assertEquals(alertChannelFor("off"), CHANNEL_LOUD);
});

Deno.test("أسماء القنوات هي نفسها اللي التطبيق بيعملها", () => {
  // العقد مع `RasayelNotificationChannels.kt` + المانيفست. الاسم متكرر في
  // `test/notification_channel_contract_test.dart` من ناحية الدارت.
  assertEquals(CHANNEL_LOUD, "messages_channel_v2");
  assertEquals(CHANNEL_SILENT, "messages_channel_v2_silent");
  assertEquals(CHANNEL_QUIET, "messages_channel_v2_quiet");
});
