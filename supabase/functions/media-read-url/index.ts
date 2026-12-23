// media-read-url: a short-lived presigned GET for one object.
// Same rules as upload, minus the owner check: any member of the chat may read.
//
// Forwarded media (2026-12-23): a forwarded message keeps the ORIGINAL path
// (chat/<A>/<uid>/<file>), so membership of the chat in the path was the wrong
// question - a member of the destination chat got not_a_member. A caller is now
// accepted when they are a member of the chat in the path OR when a live
// (not deleted, not expired) message carries that same path or its thumb in a
// chat the caller belongs to. That is exactly the rule messages_guard_media_path
// enforces at insert time, so the two cannot diverge: a forged path is rejected
// before it can ever become the referencing message.
//
// Path handling (2026-12-23): the path is normalised and validated, not
// interpreted - a leading `/`, an empty segment (`//`), a `.`/`..` segment, or
// a forbidden character is a 400, and an unrecognised shape is rejected instead
// of falling through. Thumbs are handled everywhere paths are.
//
// Multi-account (2026-12-21): the signature uses the account the object was reserved on.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const TTL_SECONDS = 900;

// ===== حسابات التخزين (توزيع الرفع على أكتر من حساب B2) =====
// كل حساب له مفاتيحه ودلوه وبكته. الحساب الأول بيقرا الأسماء القديمة
// (B2_KEY_ID … ) عشان مفيش سر قايم يتغير؛ التاني والتالت بزيادة `_2` و`_3`.
const DEFAULT_SLOT = 1;
// سقف ناعم لكل حساب: B2 بيدي ١٠ جيجا مجانًا لكل حساب، ونسيب هامش أمان.
const ACCOUNT_CAP_BYTES = Number(Deno.env.get("MEDIA_ACCOUNT_CAP_BYTES") ?? "") || 9_500_000_000;

type B2Creds = { slot: number; endpoint: string; bucket: string; region: string; keyId: string; appKey: string };

function credsFor(slot: number): B2Creds | null {
  // الحساب الأول بيقرا `_1` الأول وبعدين الاسم القديم من غير لاحقة، عشان
  // الانتقال لتسمية موحّدة (B2_KEY_ID_1 …) مايتطلبش تغيير لحظي للأسرار.
  const suffixes = slot === 1 ? ["_1", ""] : [`_${slot}`];
  const read = (name: string) => {
    for (const suffix of suffixes) {
      const value = (Deno.env.get(`${name}${suffix}`) ?? "").trim();
      if (value) return value;
    }
    return "";
  };
  const endpoint = read("B2_ENDPOINT").replace(/\/+$/, "");
  const bucket = read("B2_BUCKET");
  const region = read("B2_REGION");
  const keyId = read("B2_KEY_ID");
  const appKey = read("B2_APP_KEY");
  if (!endpoint || !bucket || !region || !keyId || !appKey) return null;
  return { slot, endpoint, bucket, region, keyId, appKey };
}

function awsFor(creds: B2Creds) {
  return new AwsClient({
    accessKeyId: creds.keyId,
    secretAccessKey: creds.appKey,
    service: "s3",
    region: creds.region,
  });
}

function baseFor(creds: B2Creds) {
  return `${creds.endpoint}/${creds.bucket}`;
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}

// نفس قواعد media_limits.safeKeyPath: مسار فيه `..` أو `//` أو بادئة `/` مش
// مسار أوبجكت حقيقي. بنرفضه بدل ما نفسّره — split على مسار بادئته `/` بيرجّع
// أول مقطع فاضي، وده بيقلب معنى المقاطع.
const FORBIDDEN = /[?#%\\\u0000-\u001f\u007f]/;

type ParsedPath = { ok: true; path: string; seg: string[] } | { ok: false; reason: string };

function parseObjectPath(raw: unknown): ParsedPath {
  if (typeof raw !== "string") return { ok: false, reason: "bad_type" };
  const path = raw.trim();
  if (!path) return { ok: false, reason: "empty" };
  if (path.length > 512) return { ok: false, reason: "too_long" };
  if (path.startsWith("/")) return { ok: false, reason: "leading_slash" };
  if (FORBIDDEN.test(path)) return { ok: false, reason: "forbidden_char" };
  const seg = path.split("/");
  for (const part of seg) {
    if (!part) return { ok: false, reason: "empty_segment" };
    if (part === "." || part === "..") return { ok: false, reason: "dot_segment" };
  }
  return { ok: true, path, seg };
}

/// رسالة حيّة (مش ممسوحة ومش منتهية) في محادثة المستدعي بتحمل نفس المسار —
/// إما كمسار أو كصورة مصغّرة. نفس شرط تريجر messages_guard_media_path بالحرف.
///
/// استعلامين عاديين عن قصد: مفيش مفتاح أجنبي بين messages وchat_members
/// (الاتنين بيشاوروا على chats)، فـ`chat_members!inner` من messages بيرجع
/// PGRST200 "Could not find a relationship" — والإمبيد الفاشل كان بيخلي كل
/// تحويل يفشل بصمت. بنجيب المحادثات اللي فيها رسالة حيّة بالمسار، وبعدين
/// نسأل chat_members لو المستدعي عضو في واحدة منهم.
/// أي خطأ بيرجّع false: الفشل بيقفل الباب، ما بيفتحهوش.
async function hasLiveMessageForPath(
  admin: { from: (table: string) => any },
  uid: string,
  path: string,
): Promise<boolean> {
  const nowIso = new Date().toISOString();
  for (const column of ["metadata->>path", "metadata->>thumb"]) {
    const { data: rows, error } = await admin
      .from("messages")
      .select("chat_id")
      .eq(column, path)
      .is("deleted_at", null)
      .or(`expires_at.is.null,expires_at.gt."${nowIso}"`)
      .limit(50);
    if (error) {
      console.log(JSON.stringify({ event: "media_forward_lookup_failed", step: "messages", column, error: error.message }));
      return false;
    }
    const chatIds = [...new Set(
      (Array.isArray(rows) ? rows : [])
        .map((row: { chat_id?: string }) => row.chat_id)
        .filter((id: unknown): id is string => typeof id === "string" && id.length > 0),
    )];
    if (chatIds.length === 0) continue;

    const { data: member, error: memberErr } = await admin
      .from("chat_members")
      .select("chat_id")
      .eq("user_id", uid)
      .in("chat_id", chatIds)
      .limit(1);
    if (memberErr) {
      console.log(JSON.stringify({ event: "media_forward_lookup_failed", step: "chat_members", column, error: memberErr.message }));
      return false;
    }
    if (Array.isArray(member) && member.length > 0) return true;
  }
  return false;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
  if (!token) return json({ error: "not_signed_in" }, 401);

  let body: { path?: string };
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }
  const parsed = parseObjectPath(body.path);
  if (!parsed.ok) return json({ error: "bad_path", reason: parsed.reason }, 400);
  const path = parsed.path;
  // مسارات مقبولة: chat/<chat_id>/<uid>/<file> · status/<uid>/<file> · avatar/<uid>/<file>
  const seg = parsed.seg;
  const kind = seg[0];
  let chatId = "", ownerId = "", fileName = "";
  if (kind === "chat" && seg.length === 4 && seg[1] && seg[2] && seg[3]) {
    chatId = seg[1]; ownerId = seg[2]; fileName = seg[3];
  } else if ((kind === "status" || kind === "avatar") && seg.length === 3 && seg[1] && seg[2]) {
    ownerId = seg[1]; fileName = seg[2];
  } else {
    return json({
      error: "bad_path",
      reason: "unknown_shape",
      expected: "chat/<chat_id>/<user_id>/<file> · status/<uid>/<file> · avatar/<uid>/<file>",
    }, 400);
  }

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: who } = await admin.auth.getUser(token);
  const uid = who?.user?.id;
  if (!uid) return json({ error: "not_signed_in" }, 401);
  // الحساب لازم يكون مفعّل (مش مجرد مسجّل).
  const { data: allowedFlag } = await admin.rpc("is_allowed", { p_user: uid });
  if (allowedFlag !== true) return json({ error: "invite_required" }, 403);

  if (kind === "status") {
    // صورة الحالة: لازم تكون حالة نشطة بنفس المسار لصاحب الفولدر،
    // ولو اللي بيقرأ مش صاحبها يبقى لازم يشوفها (نفس شرط سياسة التخزين).
    const { data: st } = await admin
      .from("statuses").select("id")
      .eq("media_path", path).eq("user_id", ownerId)
      .gt("expires_at", new Date().toISOString()).limit(1).maybeSingle();
    if (!st) return json({ error: "status_not_found" }, 404);
    if (uid !== ownerId) {
      const { data: canSee } = await admin.rpc("can_see_status_for", { p_viewer: uid, p_author: ownerId });
      if (canSee !== true) return json({ error: "not_allowed" }, 403);
    }
  }

  if (kind === "chat") {
    const { data: member } = await admin
      .from("chat_members").select("user_id").eq("chat_id", chatId).eq("user_id", uid).maybeSingle();
    // مش عضو في المحادثة اللي في المسار: ممكن تكون ميديا محوّلة — الرسالة
    // المحوّلة بتحمل مسار المحادثة الأصلية. نفس شرط التريجر.
    if (!member) {
      const forwarded = await hasLiveMessageForPath(admin, uid, path);
      if (!forwarded) return json({ error: "not_a_member" }, 403);
    }
  }

  // الحساب اللي عليه الملف: مسار قديم مالوش صف = الحساب الأول.
  let slot = DEFAULT_SLOT;
  const { data: slotRow, error: slotErr } = await admin.rpc("media_slot_for", { p_path: path });
  if (slotErr) {
    // مش بنخمّن الحساب الأول: أوبجكت على حساب ٢/٣ كان بيرجع 404 من B2،
    // والعميل كان بيعرض صورة مكسورة للأبد من غير أي سبب. الفشل يبان.
    console.log(JSON.stringify({ event: "media_slot_lookup_failed", path, error: slotErr.message }));
    return json({ error: "slot_lookup_failed" }, 500);
  }
  if (typeof slotRow === "number") slot = slotRow;
  const creds = credsFor(slot);
  if (!creds) return json({ error: "storage_not_configured", slot }, 503);
  const aws = awsFor(creds);

  const target = `${baseFor(creds)}/${path}`;
  const signed = await aws.sign(`${target}?X-Amz-Expires=${TTL_SECONDS}`, {
    method: "GET",
    aws: { signQuery: true },
  });

  return json({
    provider: "b2",
    method: "GET",
    key: path,
    url: signed.url,
    expires_at: new Date(Date.now() + TTL_SECONDS * 1000).toISOString(),
  });
});
