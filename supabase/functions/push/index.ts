// Edge Function: push
//
// بتنادي عليها الداتابيز نفسها (تريجر على messages) عن طريق pg_net — مش التطبيق.
// يعني مفيش إشعار ممكن يتبعت من غير رسالة حقيقية متخزنة في الجدول.
//
// النشر:
//   supabase functions deploy push --no-verify-jwt
// الأسرار:
//   supabase secrets set PUSH_WEBHOOK_SECRET=<نفس السر اللي في private.push_config>
//   supabase secrets set FCM_PROJECT_ID=... FCM_CLIENT_EMAIL=... FCM_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n..."
//
// ملاحظة: --no-verify-jwt مقصود، لأن pg_net مش بيبعت توكن مستخدم.
// الحماية هنا بالسر المشترك + إن الدالة مش بتثق في أي بيانات جاية من العميل.
//
// مفيش أي مكتبة خارجية هنا: التوقيع بـ WebCrypto اللي جوه Deno نفسه،
// عشان الدالة ما تقعش لو مكتبة بعيدة اتغيّرت أو وقعت.

import { createClient } from "npm:@supabase/supabase-js@2";
import { buildPushTitle } from "../_shared/notification_title.ts";
import { pushRecipients } from "../_shared/push_recipients.ts";
import { alertChannelFor, deviceWantsPush } from "../_shared/push_alert_mode.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const WEBHOOK_SECRET = Deno.env.get("PUSH_WEBHOOK_SECRET") ?? "";
const FCM_PROJECT_ID = Deno.env.get("FCM_PROJECT_ID") ?? "";
const FCM_CLIENT_EMAIL = Deno.env.get("FCM_CLIENT_EMAIL") ?? "";
const FCM_PRIVATE_KEY = (Deno.env.get("FCM_PRIVATE_KEY") ?? "").replace(/\\n/g, "\n");

/// نفس الطول اللي في private.push_config (24) — لو الداتابيز قبلت سر
/// والدالة رفضته، يبقى كل الإشعارات هتفشل من غير ما حد يفهم ليه.
const MIN_SECRET_LENGTH = 24;
/// رسالة أقدم من كده = الإشعار اتأخر أو اتكرر، مش هنبعت حد دلوقتي
const STALE_AFTER_MS = 5 * 60 * 1000;
const ACTIVE_WINDOW_MS = 30 * 1000;
/// سقف الرنّات لكل محادثة في الدقيقة. بعد كده الرسالة بتوصل صامتة:
/// نفس الإشعار بيتحدّث والعدّاد بيزيد، من غير صوت ولا اهتزاز.
/// مفيش رسالة بتضيع — الأسوأ إنها ماتعملش رنّة.
const ALERT_CAP_PER_CHAT_PER_MINUTE = 3;
/// سقف أمان لكل مستلم في الدقيقة عبر كل المحادثات — برضه صامت، مش إسقاط.
const HARD_CAP_PER_USER_PER_MINUTE = 20;
const MAX_TOKENS = 200;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/// سر فاضي أو placeholder = الدالة ترفض تشتغل خالص (مش تعدّي بصمت)
function secretIsUsable(secret: string): boolean {
  const value = secret.trim();
  if (value.length < MIN_SECRET_LENGTH) return false;
  if (value.startsWith("PUT_") || value === "CHANGE_ME") return false;
  return true;
}

/// مقارنة ثابتة الزمن: بنهش الاتنين الأول، فطول السر مش بيبان من التوقيت
async function sameSecret(given: string, expected: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const [givenHash, expectedHash] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(given)),
    crypto.subtle.digest("SHA-256", encoder.encode(expected)),
  ]);
  const a = new Uint8Array(givenHash);
  const b = new Uint8Array(expectedHash);
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

// ===== توكن Google (RS256 بـ WebCrypto، من غير مكتبة JWT) =====

function b64url(bytes: Uint8Array): string {
  let raw = "";
  for (let i = 0; i < bytes.length; i++) raw += String.fromCharCode(bytes[i]);
  return btoa(raw).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToPkcs8(pem: string): Uint8Array {
  const body = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const decoded = atob(body);
  const out = new Uint8Array(decoded.length);
  for (let i = 0; i < decoded.length; i++) out[i] = decoded.charCodeAt(i);
  return out;
}

let signingKey: CryptoKey | null = null;
let cachedToken: { value: string; expiresAt: number } | null = null;

async function googleAccessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.expiresAt > now + 60) return cachedToken.value;

  let key = signingKey;
  if (!key) {
    key = await crypto.subtle.importKey(
      "pkcs8",
      pemToPkcs8(FCM_PRIVATE_KEY),
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["sign"],
    );
    signingKey = key;
  }

  const encoder = new TextEncoder();
  const header = b64url(encoder.encode(JSON.stringify({ alg: "RS256", typ: "JWT" })));
  const claims = b64url(
    encoder.encode(
      JSON.stringify({
        iss: FCM_CLIENT_EMAIL,
        scope: "https://www.googleapis.com/auth/firebase.messaging",
        aud: "https://oauth2.googleapis.com/token",
        iat: now,
        exp: now + 3600,
      }),
    ),
  );
  const signingInput = `${header}.${claims}`;
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    encoder.encode(signingInput),
  );
  const assertion = `${signingInput}.${b64url(new Uint8Array(signature))}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });

  if (!res.ok) throw new Error(`google token failed: ${res.status} ${await res.text()}`);
  const data = await res.json();
  cachedToken = { value: data.access_token, expiresAt: now + (data.expires_in ?? 3600) };
  return cachedToken.value;
}

/// بيرجّع كمان هل التوكن ميت فعلًا. مهم: ما نمسحش التوكنات لما جوجل
/// ترد 500 أو 503 — كده انقطاع عندهم يمسح كل الأجهزة.
type PushData = Record<string, string>;

async function sendFcm(
  token: string,
  data: PushData,
  inlineReply: boolean,
  /// قناة إشعارات النظام لهذا الجهاز حسب وضعه المسجّل (patch_215).
  /// الافتراضية = نفس القناة القديمة، فالعميل القديم مايتأثرش.
  channelId: string = "messages_channel_v2",
): Promise<{ token: string; ok: boolean; dead: boolean }> {
  const accessToken = await googleAccessToken();
  // **notification + data دايمًا، بـHIGH.** قبل كده كان data-only للأجهزة
  // اللي بتدعم الردّ من الإشعار.
  //
  // السبب: على أندرويد، data-only معناها إن النظام لازم يصحّي عمليتنا
  // ويشغّل محرك Flutter عشان يرسم الإشعار. على XOS/Transsion (وأندرويد ١٥)
  // العملية بتتجمّد أو تتقتل قبل ما المحرك يخلّص تهيئة — فالإشعار يضيع
  // خالص. أما `notification + data` فـGoogle Play Services هي اللي بترسمه
  // حتى لو تطبيقنا مجمّد.
  //
  // والأخطر: data-only بـHIGH من غير إشعار ظاهر بيخلّي جوجل تنزّل أولوية
  // كل رسايلنا بعدها لـnormal — يعني المشكلة بتسوء لوحدها.
  //
  // العنوان = اسم المرسل (خصوصية: مفيش نص الرسالة على شاشة القفل).
  // الردّ من الإشعار لسه شغال عبر `supports_inline_reply` في الـdata.
  // العنوان من دالة مشتركة مع اختبار: نفس القاعدة اللي في التطبيق
  // (`notification_identity.dart`). قبل كده إشعار الجروب كان اسم المرسل
  // بس، والمستخدم مش عارف ده أنهي جروب.
  const title = buildPushTitle({
    senderName: data.sender_name,
    chatTitle: data.chat_title,
    isGroup: data.is_group,
  });
  const message: Record<string, unknown> = {
    token,
    notification: {
      title,
      body: "افتح التطبيق عشان تشوف الرسالة",
    },
    data,
    android: {
      priority: "HIGH",
      ttl: "3600s",
      notification: {
        // لازم التطبيق يكون منشئ الشانل ده، وإلا أندرويد بيرميه في شانل
        // عام من غير صوت. الأسماء متطابقة مع
        // `RasayelNotificationChannels.kt` ومع المانيفست، والقناة بتتحدد
        // لوضع تنبيه الجهاز (صوت/صامت/باهت) عشان إعدادات التطبيق تسري
        // على الإشعار اللي النظام بيرسمه والتطبيق مقفول.
        channel_id: channelId,
        // إشعار جديد لنفس المحادثة بيستبدل القديم بدل ما يتكدس
        tag: "chat_" + (data.chat_id ?? ""),
      },
    },
  };

  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${FCM_PROJECT_ID}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ message }),
    },
  );

  if (res.ok) return { token, ok: true, dead: false };

  const detail = await res.text().catch(() => "");
  // توكن ميت: UNREGISTERED أو NOT_FOUND. وINVALID_ARGUMENT لو نص الخطأ
  // بيقول إنها عن التوكن — عشان ما نمسحش أجهزة سليمة لو السبب في الحمولة.
  const dead =
    detail.includes("UNREGISTERED") ||
    detail.includes('"status":"NOT_FOUND"') ||
    (detail.includes("INVALID_ARGUMENT") && /registration token/i.test(detail));
  return { token, ok: false, dead };
}

/// نص الإشعار من غير أي قراءة زيادة: المحتوى لو موجود، وإلا اسم النوع.
function previewOf(message: {
  content?: string | null;
  type?: string | null;
}): string {
  const content = (message.content ?? "").toString().trim();
  if (content.length > 0) {
    return content.length > 90 ? content.slice(0, 90) + "…" : content;
  }
  switch ((message.type ?? "").toString()) {
    case "image":
      return "صورة";
    case "video":
      return "فيديو";
    case "voice":
      return "رسالة صوتية";
    case "sticker":
      return "ملصق";
    case "file":
      return "ملف";
    default:
      return "رسالة جديدة";
  }
}

// ===== حماية بسيطة في الذاكرة (أفضل مجهود) =====
// Edge Function ممكن تبرد وترجع، فالحماية دي مش مضمونة 100% — لكنها بتمنع
// التكرار والسبام في الحالة العادية. الضمان الحقيقي في الداتابيز (trigger واحد
// لكل رسالة) وفي الـ relay.

const seenMessages = new Map<string, number>();
/// رنّات في الدقيقة لكل محادثة ولكل مستلم.
const alertsPerChat = new Map<string, number[]>();
const alertsPerUser = new Map<string, number[]>();

function prune(now: number) {
  for (const [id, at] of seenMessages) {
    if (now - at > STALE_AFTER_MS) seenMessages.delete(id);
  }
  for (const map of [alertsPerChat, alertsPerUser]) {
    for (const [key, times] of map) {
      const fresh = times.filter((t) => now - t < 60 * 1000);
      if (fresh.length === 0) map.delete(key);
      else map.set(key, fresh);
    }
  }
}

/// alert = صوت/اهتزاز، silent = تحديث لنفس الإشعار من غير رنّة.
/// السقف لكل محادثة، مش لكل مستلم عبر المحادثات، عشان جروب مشغول
/// مايسكّتش رسالة خاصة.
function alertMode(userId: string, chatId: string, now: number): "alert" | "silent" {
  const chatKey = `${userId}:${chatId}`;
  const chatTimes = alertsPerChat.get(chatKey) ?? [];
  const userTimes = alertsPerUser.get(userId) ?? [];
  const silent =
    chatTimes.length >= ALERT_CAP_PER_CHAT_PER_MINUTE ||
    userTimes.length >= HARD_CAP_PER_USER_PER_MINUTE;
  chatTimes.push(now);
  userTimes.push(now);
  alertsPerChat.set(chatKey, chatTimes);
  alertsPerUser.set(userId, userTimes);
  return silent ? "silent" : "alert";
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function sendCallFcm(
  token: string,
  call: { id: string; chat_id: string; caller_id: string },
  callerName: string,
): Promise<{ token: string; ok: boolean; dead: boolean }> {
  const accessToken = await googleAccessToken();
  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${FCM_PROJECT_ID}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        message: {
          token,
          data: {
            type: "incoming_call",
            call_id: call.id,
            chat_id: call.chat_id,
            caller_id: call.caller_id,
            caller_name: callerName,
          },
          android: {
            priority: "HIGH",
            // المكالمة بترن 45 ثانية (expires_at). إشعار بعد كده مش مفيد.
            ttl: "45s",
          },
        },
      }),
    },
  );

  if (res.ok) return { token, ok: true, dead: false };

  const detail = await res.text().catch(() => "");
  const dead =
    detail.includes("UNREGISTERED") ||
    detail.includes('"status":"NOT_FOUND"') ||
    (detail.includes("INVALID_ARGUMENT") && /registration token/i.test(detail));
  return { token, ok: false, dead };
}

async function sendIncomingCall(callId: string): Promise<Response> {
  const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

  const { data: call } = await admin
    .from("call_sessions")
    .select("id, chat_id, caller_id, callee_id, status, expires_at")
    .eq("id", callId)
    .maybeSingle();

  if (!call) return json({ sent: 0, skipped: "call not found" });
  // المكالمة ممكن تكون خلصت أو اتلغت قبل ما النداء يوصل.
  if (call.status !== "ringing") return json({ sent: 0, skipped: "call not ringing" });
  if (call.expires_at && Date.parse(call.expires_at) <= Date.now()) {
    return json({ sent: 0, skipped: "call expired" });
  }

  const { data: caller } = await admin
    .from("profiles")
    .select("display_name, username")
    .eq("id", call.caller_id)
    .maybeSingle();
  const callerName =
    (caller?.display_name && String(caller.display_name).trim()) ||
    (caller?.username && String(caller.username).trim()) ||
    "مستخدم";

  const { data: tokens } = await admin
    .from("device_tokens")
    .select("token")
    .eq("user_id", call.callee_id);

  // نفس الجهاز ممكن يكون متسجل أكتر من مرة — إشعار واحد بس
  const uniqueTokens = [...new Set((tokens ?? []).map((t: { token: string }) => t.token))];
  if (uniqueTokens.length === 0) return json({ sent: 0 });

  const results = await Promise.all(
    uniqueTokens.slice(0, MAX_TOKENS).map((token: string) =>
      sendCallFcm(token, call, callerName)
    ),
  );

  const dead = results.filter((r) => r.dead).map((r) => r.token);
  if (dead.length > 0) {
    await admin.from("device_tokens").delete().in("token", dead);
  }

  // مفيش هنا بلاغ تسليم: علامة ✓✓ بتاعة الرسايل، مش المكالمات. الكود اللي
  // كان هنا كان منقول من مسار الرسايل وبيشاور على `targets` و`message`
  // (مش موجودين في الدالة دي)، فكان بيرمي ReferenceError بعد ما الإشعار
  // اتبعت فعلًا — يعني كل مكالمة واردة كانت الدالة بترد 500، والـoutbox
  // بيسجّلها فشل ويتعيد إرسالها.

  return json({
    sent: results.filter((r) => r.ok).length,
    dead: dead.length,
    failed: results.filter((r) => !r.ok && !r.dead).length,
  });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "method not allowed" }, 405);

  if (!secretIsUsable(WEBHOOK_SECRET)) {
    return json({ error: "webhook secret missing, short or placeholder" }, 500);
  }
  const provided = req.headers.get("x-webhook-secret") ?? "";
  if (!(await sameSecret(provided, WEBHOOK_SECRET))) {
    return json({ error: "unauthorized" }, 401);
  }
  if (!FCM_PROJECT_ID || !FCM_CLIENT_EMAIL || !FCM_PRIVATE_KEY) {
    return json({ error: "FCM secrets not set" }, 500);
  }

  // 1) الرسالة جاية من التريجر، مش من عميل
  // الـ webhook بيبعت رقم الرسالة بس — مفيش نص رسالة بيسافر على الشبكة.
  // بنقرا الصف من الداتابيز بنفسنا بعد كده.
  const body = await req.json().catch(() => null);
  // فرع المكالمات: تريجر call_sessions (patch_079) بيبعت {table:'call_sessions',
  // call_id} بدل message_id. المسار منفصل تمامًا عن مسار الرسايل اللي تحت.
  // من غيره المكالمة كانت بترجع 400 "message_id must be a uuid" — يعني
  // المكالمات الواردة والتطبيق مقفول مكانتش بتوصل بوش خالص.
  if (body?.table === "call_sessions" || typeof body?.call_id === "string") {
    const callId = body?.call_id;
    if (typeof callId !== "string" || !UUID_RE.test(callId)) {
      return json({ error: "call_id must be a uuid" }, 400);
    }
    return await sendIncomingCall(callId);
  }
  const messageId = body?.message_id ?? body?.record?.id;
  if (typeof messageId !== "string" || !UUID_RE.test(messageId)) {
    return json({ error: "message_id must be a uuid" }, 400);
  }

  const now = Date.now();
  prune(now);

  if (seenMessages.has(messageId)) {
    return json({ sent: 0, skipped: "duplicate" });
  }
  seenMessages.set(messageId, now);

  const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

  // 2) نتأكد إن الرسالة فعلاً في الجدول (الحقيقة من الداتابيز نفسها)
  const { data: message } = await admin
    .from("messages")
    .select("id, chat_id, sender_id, seq, deleted_at, type, content, metadata, created_at, client_msg_id")
    .eq("id", messageId)
    .maybeSingle();

  if (!message || message.deleted_at) return json({ sent: 0, skipped: "not found" });
  if (message.type === "system") return json({ sent: 0, skipped: "system message" });

  const createdAt = message.created_at ? Date.parse(message.created_at) : 0;
  if (createdAt > 0 && now - createdAt > STALE_AFTER_MS) {
    return json({ sent: 0, skipped: "stale" });
  }

  // 3) باقي الأعضاء، ما عدا اللي قاعد قدام الشاشة دلوقتي
  //
  // مفيش أي استبعاد بحسب last_seen_at: كل رسالة بتتبعت لكل المستلمين.
  // السكوت بيحصل على الجهاز نفسه — لو المستخدم فاتح نفس المحادثة، التطبيق
  // مش بيعرض إشعار. كده مفيش نافذة ٣٠ ثانية يضيع فيها إشعار، ومفيش سباق
  // بين النبضة والرسالة.
  const { data: members } = await admin
    .from("chat_members")
    .select("user_id, muted_until")
    .eq("chat_id", message.chat_id)
    .neq("user_id", message.sender_id);

  // الكاتم المحادثة: مفيش إشعار ليه، لكن الرسالة عادية في الشات.
  //
  // القاعدة (المرسل مايستقبلش إشعار على رسالته، والمكتوم مايوصلهوش) بقت في
  // `_shared/push_recipients.ts` ومختبرة في `push_recipients_test.ts` — عيب
  // «إشعارات بتوصل لرسايلي أنا» (عبدالله، ٣٠ ديسمبر) بقى ليه تست مش تعليق.
  const memberIds = pushRecipients(members, message.sender_id, now);
  if (memberIds.length === 0) return json({ sent: 0, skipped: "muted or empty" });

  const modes = new Map<string, "alert" | "silent">();
  for (const id of memberIds) modes.set(id, alertMode(id, message.chat_id, now));

  // اسم المرسل مرة واحدة، والنص مرة واحدة: الحمولة بقت هي مصدر الإشعار
  const { data: sender } = await admin
    .from("profiles")
    .select("id, display_name, username")
    .eq("id", message.sender_id)
    .maybeSingle();

  // اسم الجروب مع الحمولة: التطبيق وهو مقفول مالوش قايمة محادثات، فمن غير
  // الاسم ده إشعار الجروب بيبقى اسم المرسل بس ومش عارف ده أنهي جروب.
  // للفردية مفيش عنوان — اسم المرسل هو اللي بيبان.
  const { data: chat } = await admin
    .from("chats")
    .select("id, type, title")
    .eq("id", message.chat_id)
    .maybeSingle();
  const isGroup = chat?.type === "group";
  const chatTitle = isGroup ? String(chat?.title ?? "").trim() : "";

  const senderName = (sender?.display_name ?? sender?.username ?? "")
    .toString()
    .trim();
  const bodyText = previewOf(message);
  const sentAt = new Date(now).toISOString();

  const { data: tokens } = await admin
    .from("device_tokens")
    .select("token, user_id, supports_inline_reply, device_id, updated_at, alert_mode")
    .in("user_id", memberIds);

  // إشعار واحد لكل جهاز: نفس الجهاز ممكن يكون عنده أكتر من توكن (تنصيب
  // قديم أو توكن اتجدد)، وبناخد أحدث توكن لكل (مستخدم، جهاز).
  type Target = {
    token: string;
    userId: string;
    inlineReply: boolean;
    /// وضع التنبيه المختار على الجهاز: loud/silent/faded/off (patch_215).
    alertMode: string | null;
    updatedAt: number;
  };
  const byDevice = new Map<string, Target>();
  for (const t of tokens ?? []) {
    const row = t as {
      token: string;
      user_id: string;
      supports_inline_reply?: boolean | null;
      device_id?: string | null;
      updated_at?: string | null;
      alert_mode?: string | null;
    };
    const key = `${row.user_id}:${row.device_id ?? row.token}`;
    const at = row.updated_at ? Date.parse(row.updated_at) || 0 : 0;
    const prev = byDevice.get(key);
    if (!prev || at >= prev.updatedAt) {
      byDevice.set(key, {
        token: row.token,
        userId: row.user_id,
        inlineReply: row.supports_inline_reply === true,
        alertMode: row.alert_mode ?? null,
        updatedAt: at,
      });
    }
  }
  // «مقفول» على الجهاز = مفيش إشعار خالص. قبل patch_215 الجهاز ده كان
  // بيستقبل إشعار النظام رغم إن المستخدم قافل النوع من الإعدادات.
  const wanted = [...byDevice.values()].filter((t) => deviceWantsPush(t.alertMode));
  const closedDevices = byDevice.size - wanted.length;
  if (wanted.length === 0) {
    return json({ sent: 0, skipped: "closed on all devices" });
  }

  const targets = wanted.slice(0, MAX_TOKENS);
  const results = await Promise.all(
    targets.map((t) =>
      sendFcm(
        t.token,
        {
          type: "new_message",
          chat_id: message.chat_id,
          sender_id: message.sender_id,
          sender_name: senderName,
          ...(isGroup ? { is_group: "1" } : {}),
          ...(chatTitle ? { chat_title: chatTitle } : {}),
          body: bodyText,
          seq: String(message.seq ?? ""),
          message_id: message.id,
          // مفتاح الإرسال بتاع العميل: التطبيق بيستخدمه يمنع إشعار رسالة
          // لسه في طابور الإرسال بتاعه.
          ...(message.client_msg_id ? { client_msg_id: String(message.client_msg_id) } : {}),
          sent_at: sentAt,
          ...(t.inlineReply ? { supports_inline_reply: "1" } : {}),
          // فوق سقف المحادثة: تحديث صامت لنفس الإشعار + عدّاد
          ...(modes.get(t.userId) === "silent" ? { silent: "1" } : {}),
        },
        t.inlineReply,
        alertChannelFor(t.alertMode),
      )
    ),
  );

  const dead = results.filter((r) => r.dead).map((r) => r.token);
  if (dead.length > 0) {
    await admin.from("device_tokens").delete().in("token", dead);
  }

  return json({
    sent: results.filter((r) => r.ok).length,
    dead: dead.length,
    failed: results.filter((r) => !r.ok && !r.dead).length,
    data_only: wanted.filter((t) => t.inlineReply).length,
    closed: closedDevices,
    silent: [...byDevice.keys()].filter((k) => modes.get(k.split(":")[0]) === "silent").length,
  });
});
