// media-read-url: a short-lived presigned GET for one object.
// Same rules as upload, minus the owner check: any member of the chat may read.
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

// CDN (2026-12-21): when MEDIA_CDN_BASE is set, the URL handed to the client points at the
// Cloudflare proxy instead of straight at B2. The proxy verifies this signature window, then
// serves from Cloudflare's cache; a cache miss goes to B2 from Cloudflare's network, which the
// Bandwidth Alliance does not bill as egress. Unset = exactly the old behaviour, so rollback is
// deleting the variable.
const CDN_BASE = (Deno.env.get("MEDIA_CDN_BASE") ?? "").replace(/\/+$/, "");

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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
  if (!token) return json({ error: "not_signed_in" }, 401);

  let body: { path?: string };
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }
  const path = (body.path ?? "").replace(/^\/+/, "");
  // مسارات مقبولة: chat/<chat_id>/<uid>/<file> · status/<uid>/<file> · avatar/<uid>/<file>
  const seg = path.split("/");
  const kind = seg[0];
  let chatId = "", ownerId = "", fileName = "";
  if (kind === "chat" && seg.length === 4 && seg[1] && seg[2] && seg[3]) {
    chatId = seg[1]; ownerId = seg[2]; fileName = seg[3];
  } else if ((kind === "status" || kind === "avatar") && seg.length === 3 && seg[1] && seg[2]) {
    ownerId = seg[1]; fileName = seg[2];
  } else {
    return json({ error: "bad_path" }, 400);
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
    if (!member) return json({ error: "not_a_member" }, 403);
  }

  // الحساب اللي عليه الملف: مسار قديم مالوش صف = الحساب الأول.
  let slot = DEFAULT_SLOT;
  const { data: slotRow, error: slotErr } = await admin.rpc("media_slot_for", { p_path: path });
  if (!slotErr && typeof slotRow === "number") {
    slot = slotRow;
  } else if (slotErr) {
    console.log(JSON.stringify({ event: "media_slot_lookup_failed", path, error: slotErr.message }));
  }
  const creds = credsFor(slot);
  if (!creds) return json({ error: "storage_not_configured", slot }, 503);
  const aws = awsFor(creds);

  const target = `${baseFor(creds)}/${path}`;
  const signed = await aws.sign(`${target}?X-Amz-Expires=${TTL_SECONDS}`, {
    method: "GET",
    aws: { signQuery: true },
  });

  // المسار على البروكسي: /<b2-host>/<bucket>/<key>?<نفس توقيع B2 كما هو>
  const host = creds.endpoint.replace(/^https?:\/\//, "");
  const url = CDN_BASE
    ? `${CDN_BASE}/${host}/${creds.bucket}/${path}?${new URL(signed.url).searchParams.toString()}`
    : signed.url;

  return json({
    provider: "b2",
    method: "GET",
    key: path,
    url,
    expires_at: new Date(Date.now() + TTL_SECONDS * 1000).toISOString(),
  });
});
