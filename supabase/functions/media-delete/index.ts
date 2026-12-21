// media-delete: remove one object. No URL is handed out; the delete happens here.
// Same rule as the storage delete policy today: a member of the chat, and only files in
// their own folder.
//
// Multi-account (2026-12-21): the DELETE goes to the account the object was reserved on, and
// the reservation is released so that space can be used again.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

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
  if (uid !== ownerId) return json({ error: "not_your_folder" }, 403);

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
  const account: B2Creds = creds;

  // B2 مابيمسحش الأوبجكت: الـDELETE بيسيب نسخة مخفية أو علامة حذف، والمساحة
  // بتفضل محسوبة. عشان الحذف يرجّع مساحة فعلًا، بنمسح نسخ المفتاح ده كلها.
  async function purgeVersions(target: string): Promise<number> {
    let removed = 0;
    let marker = "";
    for (let page = 0; page < 10; page++) {
      const qs = new URLSearchParams({ versions: "", prefix: target, "max-keys": "100" });
      if (marker) qs.set("key-marker", marker);
      const list = await aws.fetch(`${baseFor(account)}?${qs.toString()}`, { method: "GET" });
      if (!list.ok) break;
      const xml = await list.text();
      const ids: string[] = [];
      for (const tag of ["Version", "DeleteMarker"]) {
        for (const block of xml.split(`<${tag}>`).slice(1)) {
          const key = (block.match(/<Key>([^<]*)<\/Key>/) ?? [])[1];
          const id = (block.match(/<VersionId>([^<]*)<\/VersionId>/) ?? [])[1];
          if (key === target && id) ids.push(id);
        }
      }
      for (const id of ids) {
        const del = await aws.fetch(
          `${baseFor(account)}/${target}?versionId=${encodeURIComponent(id)}`,
          { method: "DELETE" },
        );
        if (del.ok || del.status === 404) removed++;
      }
      const truncated = /<IsTruncated>true<\/IsTruncated>/.test(xml);
      const next = (xml.match(/<NextKeyMarker>([^<]*)<\/NextKeyMarker>/) ?? [])[1] ?? "";
      if (!truncated || !next) break;
      marker = next;
    }
    return removed;
  }

  const res = await aws.fetch(`${baseFor(creds)}/${path}`, { method: "DELETE" });
  if (res.status === 404 || res.ok) {
    const purged = await purgeVersions(path);
    // حرّر الحجز عشان الحساب يستقبل نفس الحجم تاني.
    const { error: relErr } = await admin.rpc("media_release_slot", { p_path: path });
    if (relErr) console.log(JSON.stringify({ event: "media_release_failed", path, error: relErr.message }));
    if (purged === 0) console.log(JSON.stringify({ event: "media_delete_versions_left", path }));
  }
  if (res.status === 404) return json({ deleted: true, already: true });
  if (!res.ok) return json({ error: "delete_failed", status: res.status }, 500);
  return json({ deleted: true });
});
