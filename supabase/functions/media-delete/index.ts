// media-delete: remove one object. No URL is handed out; the delete happens here.
// Same rule as the storage delete policy today: a member of the chat, and only files in
// their own folder.
//
// Multi-account (2026-12-21): the DELETE goes to the account the object was reserved on, and
// the reservation is released so that space can be used again.
//
// Server mode (2026-12-21, disappearing messages): the database job that purges expired
// messages has no user token, so it calls this function with the shared webhook secret and a
// list of paths. Those paths belong to messages that are already gone, so the ownership check
// does not apply; the secret is the same one media-cleanup uses. After a path is deleted here
// its row in media_deletion_queue is removed, which is how the database knows the object is
// really gone and stops retrying.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-webhook-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const WEBHOOK_SECRET = Deno.env.get("PUSH_WEBHOOK_SECRET") ?? "";
const MAX_PATHS = 200;

// ===== حسابات التخزين (توزيع الرفع على أكتر من حساب B2) =====
// كل حساب له مفاتيحه ودلوه وبكته. الحساب الأول بيقرا الأسماء القديمة
// (B2_KEY_ID … ) عشان مفيش سر قايم يتغير؛ التاني والتالت بزيادة `_2` و`_3`.
const DEFAULT_SLOT = 1;
// سقف ناعم لكل حساب: B2 بيدي ١٠ جيجا مجانًا لكل حساب، ونسيب هامش أمان.
const ACCOUNT_CAP_BYTES = Number(Deno.env.get("MEDIA_ACCOUNT_CAP_BYTES") ?? "") || 9_500_000_000;

type B2Creds = { slot: number; endpoint: string; bucket: string; region: string; keyId: string; appKey: string };

function credsFor(slot: number): B2Creds | null {
  // الحساب الأول بيقرا `_1` الأول وبعدين الاسم القديم من غير لاحقة، عشان
  // الانتقال لتسمية موحّدة (B2_KEY_ID_1 … ) مايتطلبش تغيير لحظي للأسرار.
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

async function sameSecret(a: string, b: string): Promise<boolean> {
  const enc = new TextEncoder();
  const [ha, hb] = await Promise.all([
    crypto.subtle.digest("SHA-256", enc.encode(a)),
    crypto.subtle.digest("SHA-256", enc.encode(b)),
  ]);
  const va = new Uint8Array(ha), vb = new Uint8Array(hb);
  let diff = 0;
  for (let i = 0; i < va.length; i++) diff |= va[i] ^ vb[i];
  return diff === 0;
}

// B2 مابيمسحش الأوبجكت: الـDELETE بيسيب نسخة مخفية أو علامة حذف، والمساحة
// بتفضل محسوبة. عشان الحذف يرجّع مساحة فعلًا، بنمسح نسخ المفتاح ده كلها.
async function purgeVersions(aws: AwsClient, base: string, target: string): Promise<number> {
  let removed = 0;
  let marker = "";
  for (let page = 0; page < 10; page++) {
    const qs = new URLSearchParams({ versions: "", prefix: target, "max-keys": "100" });
    if (marker) qs.set("key-marker", marker);
    const list = await aws.fetch(`${base}?${qs.toString()}`, { method: "GET" });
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
        `${base}/${target}?versionId=${encodeURIComponent(id)}`,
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

// مسار واحد بيتشال من الحساب اللي عليه فعلًا، وبعده بيتحرر حجزه.
// بترجّع true لو الأوبجكت مش موجود خلاص (اتمسح أو ماكانش موجود أصلًا).
async function deleteOne(
  admin: ReturnType<typeof createClient>,
  path: string,
): Promise<{ ok: boolean; already: boolean; purged: number }> {
  let slot = DEFAULT_SLOT;
  const { data: slotRow, error: slotErr } = await admin.rpc("media_slot_for", { p_path: path });
  if (!slotErr && typeof slotRow === "number") {
    slot = slotRow;
  } else if (slotErr) {
    console.log(JSON.stringify({ event: "media_slot_lookup_failed", path, error: slotErr.message }));
  }
  const creds = credsFor(slot);
  if (!creds) return { ok: false, already: false, purged: 0 };
  const aws = awsFor(creds);

  const res = await aws.fetch(`${baseFor(creds)}/${path}`, { method: "DELETE" });
  const already = res.status === 404;
  let purged = 0;
  if (res.status === 404 || res.ok) {
    purged = await purgeVersions(aws, baseFor(creds), path);
    const { error: relErr } = await admin.rpc("media_release_slot", { p_path: path });
    if (relErr) console.log(JSON.stringify({ event: "media_release_failed", path, error: relErr.message }));
    if (purged === 0) console.log(JSON.stringify({ event: "media_delete_versions_left", path }));
  }
  return { ok: res.status === 404 || res.ok, already, purged };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  let body: { path?: string; paths?: unknown };
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  // ===== وضع السيرفر: قائمة مسارات من جوب الداتابيز =====
  // السر هو نفس سر media-cleanup، ومفيش توكن مستخدم هنا لأن النداء من pg_cron.
  const secretHeader = req.headers.get("x-webhook-secret") ?? "";
  if (Array.isArray(body.paths)) {
    if (WEBHOOK_SECRET.length < 24) return json({ error: "webhook secret missing or short" }, 500);
    if (!(await sameSecret(secretHeader, WEBHOOK_SECRET))) return json({ error: "unauthorized" }, 401);

    const paths: string[] = [...new Set<string>(
      (body.paths as unknown[]).filter(
        (p: unknown): p is string => typeof p === "string" && p.length > 0 && !p.includes("..") && !p.startsWith("/"),
      ),
    )].slice(0, MAX_PATHS);
    if (paths.length === 0) return json({ mode: "server", requested: 0, deleted: 0, failed: 0 });

    const done: string[] = [];
    const failed: string[] = [];
    let purgedVersions = 0;
    for (const path of paths) {
      try {
        const r = await deleteOne(admin, path);
        if (r.ok) {
          done.push(path);
          purgedVersions += r.purged;
        } else {
          failed.push(path);
        }
      } catch (error) {
        console.log(JSON.stringify({ event: "media_delete_failed", path, error: String(error) }));
        failed.push(path);
      }
    }

    // الطابور بيتفضّى للمسارات اللي اتأكد حذفها. اللي فشل بيفضل، وجوب
    // إعادة المحاولة في الداتابيز بينادي تاني.
    if (done.length > 0) {
      const { error: qErr } = await admin.from("media_deletion_queue").delete().in("path", done);
      if (qErr) console.log(JSON.stringify({ event: "media_queue_cleanup_failed", error: qErr.message }));
    }

    return json({
      mode: "server",
      requested: paths.length,
      deleted: done.length,
      failed: failed.length,
      failed_paths: failed.slice(0, 20),
      purged_versions: purgedVersions,
    });
  }

  // ===== وضع المستخدم (زي ما كان): مسار واحد من التطبيق =====
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
  if (!token) return json({ error: "not_signed_in" }, 401);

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
  void fileName;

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

  const r = await deleteOne(admin, path);
  if (!r.ok) return json({ error: "delete_failed" }, 500);
  if (r.already) return json({ deleted: true, already: true });
  return json({ deleted: true });
});
