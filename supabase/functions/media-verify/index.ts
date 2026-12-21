// media-verify: بعد ما الكلاينت يرفع على B2، بيتأكد من الحجم الحقيقي بـHEAD
// ويمسح فورًا لو تعدّى حد النوع. الحد في media-upload-url هو وعد من الكلاينت؛
// ده الفحص اللي بيثبت الكلام.
//
// Multi-account (2026-12-21): the HEAD goes to the account the object was reserved on.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const MB = 1024 * 1024;
const VIDEO_EXT = new Set(["mp4", "mov", "m4v"]);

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
  if (req.method === "OPTIONS") return new Response("ok", { headers: { ...CORS } });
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
    console.log(JSON.stringify({ event: "media_verify_rejected", reason: "bad_path", path }));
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
  if (uid !== ownerId) return json({ error: "not_your_folder" }, 403);
  if (kind === "chat") {
    const { data: member } = await admin
      .from("chat_members").select("user_id").eq("chat_id", chatId).eq("user_id", uid).maybeSingle();
    if (!member) return json({ error: "not_a_member" }, 403);
  }

  const ext = (fileName.split(".").pop() ?? "").toLowerCase();
  // الحد 150MB لكل المسارات بدون استثناء (قرار المستخدم 2026-12-21).
  const limit = 150 * MB;

  // الحساب اللي عليه الملف: مسار قديم مالوش صف = الحساب الأول.
  let slot = DEFAULT_SLOT;
  const { data: slotRow, error: slotErr } = await admin.rpc("media_slot_for", { p_path: path });
  if (!slotErr && typeof slotRow === "number") {
    slot = slotRow;
  } else if (slotErr) {
    console.log(JSON.stringify({ event: "media_slot_lookup_failed", path, error: slotErr.message }));
  }
  const creds = credsFor(slot);
  if (!creds) return json({ ok: false, error: "storage_not_configured", slot }, 503);
  const aws = awsFor(creds);
  const base = baseFor(creds);

  const head = await aws.fetch(`${base}/${path}`, { method: "HEAD" });
  if (head.status === 404) return json({ ok: false, error: "not_found" }, 404);
  if (!head.ok) {
    console.log(JSON.stringify({ event: "media_verify_head_failed", status: head.status, path }));
    return json({ ok: false, error: "head_failed", status: head.status }, 502);
  }
  const size = Number(head.headers.get("content-length") ?? "0");

  if (size > limit) {
    const del = await aws.fetch(`${base}/${path}`, { method: "DELETE" });
    console.log(JSON.stringify({
      event: "media_verify_deleted_oversize",
      path, size, limit, deleted: del.ok || del.status === 404,
    }));
    return json({ ok: false, error: "oversize_deleted", size, limit_bytes: limit, deleted: del.ok || del.status === 404 }, 413);
  }

  return json({ ok: true, size, limit_bytes: limit });
});
