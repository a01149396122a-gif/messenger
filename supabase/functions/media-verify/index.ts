// media-verify: بعد ما الكلاينت يرفع على B2، بيتأكد من الحجم الحقيقي بـHEAD
// ويمسح فورًا لو تعدّى حد النوع. الحد في media-upload-url هو وعد من الكلاينت؛
// ده الفحص اللي بيثبت الكلام.
//
// Multi-account (2026-12-21): the HEAD goes to the account the object was reserved on.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";
import { extOf, limitForExt, limitForMime, safeKeyPath, UNKNOWN_MAX } from "../_shared/media_limits.ts";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
// الحدود لكل نوع في `../_shared/media_limits.ts` — نفس الجدول اللي
// media-upload-url بيستخدمه. قبل كده كان فيه سقف واحد 150MB هنا، فملف
// نصي 149MB كان بيعدي من البوابتين.

// ===== حسابات التخزين (توزيع الرفع على أكتر من حساب B2) =====
// كل حساب له مفاتيحه ودلوه وبكته. الحساب الأول بيقرا الأسماء القديمة
// (B2_KEY_ID … ) عشان مفيش سر قايم يتغير؛ التاني والتالت بزيادة `_2` و`_3`.
const DEFAULT_SLOT = 1;
// نفس مهلة لينك الرفع في media-upload-url. الحجز أقصر من كده يعتبر لسه شغّال.
const TTL_SECONDS = 900;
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

/// بيفك حجز المسار في media_storage_objects (وبيرجّع المساحة للحساب).
/// بيرجع false لو الـRPC رفض، عشان الرد يبان فيه إن الحجز لسه قايم.
type RpcOnly = { rpc: (fn: string, args: Record<string, unknown>) => Promise<{ error: { message: string } | null }> };

async function releaseSlot(admin: RpcOnly, path: string): Promise<boolean> {
  const { error } = await admin.rpc("media_release_slot", { p_path: path });
  if (error) {
    console.log(JSON.stringify({ event: "media_release_failed", path, error: error.message }));
    return false;
  }
  return true;
}

/// بيفك حجز المسار **بس** لو الصف أقدم من p_min_age_seconds. الفحص والفك في
/// ترانزاكشن واحدة في الداتابيز: قراءة العمر من هنا وفك الحجز بعدها كان بيسيب
/// فجوة يحصل فيها حجز جديد يتفك بالغلط.
type StaleReleaser = {
  rpc: (
    fn: string,
    args: Record<string, unknown>,
  ) => Promise<{ data: number | null; error: { message: string } | null }>;
};

async function releaseStaleSlot(admin: StaleReleaser, path: string): Promise<boolean> {
  const { data, error } = await admin.rpc("media_release_slot_if_stale", {
    p_path: path,
    p_min_age_seconds: TTL_SECONDS,
  });
  if (error) {
    console.log(JSON.stringify({ event: "media_release_if_stale_failed", path, error: error.message }));
    return false;
  }
  return typeof data === "number";
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: { ...CORS } });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
  if (!token) return json({ error: "not_signed_in" }, 401);

  let body: { path?: unknown };
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }
  const checked = safeKeyPath(body.path);
  if (!checked.ok) {
    console.log(JSON.stringify({ event: "media_verify_rejected", reason: checked.reason, path: body.path }));
    return json({ error: "bad_path", reason: checked.reason }, 400);
  }
  const path = checked.path;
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

  const ext = extOf(fileName);
  // امتداد مش معروف (ملف قديم) بيتسجل في اللوج، والحد بيتحدد من الـHEAD كمان.
  const byExt = limitForExt(ext);
  if (byExt === null) {
    console.log(JSON.stringify({ event: "media_verify_unknown_ext", path, ext }));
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
  if (!creds) return json({ ok: false, error: "storage_not_configured", slot }, 503);
  const aws = awsFor(creds);
  const base = baseFor(creds);

  const head = await aws.fetch(`${base}/${path}`, { method: "HEAD" });
  if (head.status === 404) {
    // مفيش ملف. الحجز بيتفك **بس** بعد TTL_SECONDS: قبل كده ممكن الكلاينت لسه
    // بيرفع، وفكه بدري بيفتح حلقة: احجز → verify (404) → يتفك الحجز → ارفع
    // باللينك اللي لسه صالح → أوبجكت على B2 من غير أي حجز ولا حساب مساحة.
    const released = await releaseStaleSlot(admin, path);
    console.log(JSON.stringify({ event: "media_verify_not_found", path, slot, released }));
    return json({ ok: false, error: "not_found", released }, 404);
  }
  if (!head.ok) {
    console.log(JSON.stringify({ event: "media_verify_head_failed", status: head.status, path }));
    return json({ ok: false, error: "head_failed", status: head.status }, 502);
  }
  const size = Number(head.headers.get("content-length") ?? "0");

  // النوع اللي الكلاينت رفع بيه فعلاً (اللينك موقّع بـcontent-type، فB2 بيرجّعه).
  // الحد الأضيق بين الامتداد والنوع: ملف `.xyz` معلن `image/jpeg` كان بياخد
  // UNKNOWN_MAX (150MB) من الامتداد لوحده، وده كان بيفتح تجاوز حد الصور.
  const headMime = (head.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
  const byMime = headMime ? limitForMime(headMime) : null;
  const limit = byExt !== null && byMime !== null ? Math.min(byExt, byMime) : (byExt ?? byMime ?? UNKNOWN_MAX);

  // الحجم المعلَن من الكلاينت مقابل الحجم الحقيقي على B2.
  // رفع اتقطع بيسيب أوبجكت بحجم أقل (أو بافر مش مكتوب بحجم أكبر) — و`head`
  // بيرجّع اللي على B2 فعلاً، فالمقارنة دي هي اللي بتكشفه. قبل كده الدالة
  // كانت بتقيس الوجود والحد الأقصى بس، فـ12 بايت من صورة و12 ميجا أصفار
  // عدّوا كأنهم نجاح.
  const declared = Number((body as { size?: unknown }).size ?? 0);
  if (Number.isFinite(declared) && declared > 0 && size !== declared) {
    const del = await aws.fetch(`${base}/${path}`, { method: "DELETE" });
    const deleted = del.ok || del.status === 404;
    const released = deleted ? await releaseSlot(admin, path) : false;
    console.log(JSON.stringify({
      event: "media_verify_size_mismatch",
      path, size, declared, slot, deleted, released,
    }));
    return json({
      ok: false, error: "size_mismatch", size, declared,
      deleted, released,
    }, 409);
  }

  if (size > limit) {
    const del = await aws.fetch(`${base}/${path}`, { method: "DELETE" });
    // الحجز بيتفك بس لو الملف اتشال فعلاً: لو الـDELETE فشل والملف لسه على B2،
    // فك الحجز كان بيرجّع المساحة للحساب ويسيب الملف محسوب صفر.
    const deleted = del.ok || del.status === 404;
    const released = deleted ? await releaseSlot(admin, path) : false;
    if (!deleted) {
      console.log(JSON.stringify({
        event: "media_verify_delete_failed", path, size, slot, status: del.status,
      }));
    }
    console.log(JSON.stringify({
      event: "media_verify_deleted_oversize",
      path, size, limit, slot, head_mime: headMime, deleted, released,
    }));
    return json({
      ok: false, error: "oversize_deleted", size, limit_bytes: limit,
      head_mime: headMime, deleted, released,
    }, 413);
  }

  // الحجم الحقيقي بيتكتب في صف الحجز: الكلاينت حجز بالحجم اللي قاله، والفرق
  // بينه وبين اللي على B2 هو اللي كان بيخلي الحساب يزوغ.
  const { error: reconcileErr } = await admin.rpc("media_set_object_bytes", { p_path: path, p_bytes: size });
  if (reconcileErr) {
    console.log(JSON.stringify({ event: "media_verify_reconcile_failed", path, error: reconcileErr.message }));
  }

  return json({ ok: true, size, limit_bytes: limit, head_mime: headMime, slot, reconciled: !reconcileErr });
});
