// Edge Function: media-cleanup
// ١) حذف من تخزين سوبابيز عبر Storage API (سوبابيز بتمنع الحذف المباشر من storage.objects).
// ٢) حذف مسارات محددة من B2 (بعد التحويل، الميديا بتبقى هناك بمسار chat/<chat>/<user>/<file>).
// ٣) مسح يتامى B2 (أقدم من مدة ومش في قائمة المسارات الحية).
// ٤) قياس استهلاك كل بكت وتسجيله في public.b2_usage، وتنبيه عند ٨٠٪ من السقف.
//
// Multi-account (2026-12-21): الميديا بقت موزعة على أكتر من حساب B2. كل عملية هنا
// بقت بتلف على الحسابات المضبوطة: الحذف بيعرف حساب كل مسار من
// public.media_storage_objects، والمسح والقياس بيمشوا حساب حساب.
// لو مفيش غير حساب واحد مضبوط، الدالة بتعمل بالظبط اللي كانت بتعمله قبل التوزيع.

import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
  Deno.env.get("SUPABASE_SECRET_KEY") ??
  Deno.env.get("SB_SECRET_KEY") ?? "";
const WEBHOOK_SECRET = Deno.env.get("PUSH_WEBHOOK_SECRET") ?? "";

const ALLOWED_BUCKETS = new Set(["chat-media", "stickers"]);
const MAX_PATHS = 500;
const MAX_LIST_PAGES = 60;
// سقف ناعم لكل حساب (نفس اللي media-upload-url بيحجز بيه)، قابل للتغيير من البيئة.
const CAP_BYTES = Number(Deno.env.get("MEDIA_ACCOUNT_CAP_BYTES") ?? "") || 9_500_000_000;
const ALERT_PERCENT = 80;

// ===== حسابات التخزين =====
const DEFAULT_SLOT = 1;
const SLOTS = [1, 2, 3];

type B2Creds = { slot: number; endpoint: string; bucket: string; region: string; keyId: string; appKey: string };

function credsFor(slot: number): B2Creds | null {
  const suffix = slot === 1 ? "" : `_${slot}`;
  const read = (name: string) => (Deno.env.get(`${name}${suffix}`) ?? "").trim();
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

const CORS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-webhook-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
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

function xmlValues(xml: string, tag: string): string[] {
  const out: string[] = [];
  const re = new RegExp(`<${tag}>([^<]*)</${tag}>`, "g");
  let m: RegExpExecArray | null;
  while ((m = re.exec(xml)) !== null) out.push(m[1]);
  return out;
}

type B2Object = { key: string; size: number; lastModified: number; slot: number };

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  if (WEBHOOK_SECRET.length < 24) {
    return json({ error: "webhook secret missing or short" }, 500);
  }
  const provided = req.headers.get("x-webhook-secret") ?? "";
  if (!(await sameSecret(provided, WEBHOOK_SECRET))) {
    return json({ error: "unauthorized" }, 401);
  }
  if (!SUPABASE_URL || !SERVICE_ROLE_KEY) return json({ error: "not_configured" }, 503);

  const body = await req.json().catch(() => null);
  const mode = typeof body?.mode === "string" ? body.mode : "";
  const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // ===== ١) حذف من تخزين سوبابيز =====
  const rawPaths = Array.isArray(body?.paths) ? body.paths : null;
  if (rawPaths !== null) {
    const bucket = typeof body?.bucket === "string" ? body.bucket : "";
    if (!ALLOWED_BUCKETS.has(bucket)) return json({ error: "bucket_not_allowed" }, 400);
    const paths: string[] = [...new Set<string>(
      (rawPaths as unknown[]).filter((p: unknown): p is string => typeof p === "string" && p.length > 0 && !p.includes("..")),
    )].slice(0, MAX_PATHS);
    if (paths.length === 0) return json({ mode: "storage", requested: 0, deleted: 0, failed: 0 });

    let deleted = 0;
    const failed: string[] = [];
    for (let i = 0; i < paths.length; i += 100) {
      const chunk = paths.slice(i, i + 100);
      const { data, error } = await admin.storage.from(bucket).remove(chunk);
      if (error) failed.push(...chunk);
      else deleted += Array.isArray(data) ? data.length : 0;
    }
    return json({ mode: "storage", requested: paths.length, deleted, failed: failed.length });
  }

  const accounts: B2Creds[] = SLOTS.map(credsFor).filter((c): c is B2Creds => c !== null);
  if (accounts.length === 0) return json({ error: "b2_not_configured" }, 503);

  type B2Client = { aws: { fetch(input: string, init?: RequestInit): Promise<Response> }; base: string };
  const clients = new Map<number, B2Client>();
  for (const acc of accounts) clients.set(acc.slot, { aws: awsFor(acc), base: baseFor(acc) });
  async function listB2(slot: number, prefix: string): Promise<B2Object[] | { error: string }> {
    const client = clients.get(slot);
    if (!client) return { error: `slot_not_configured ${slot}` };
    const keys: B2Object[] = [];
    let token = "";
    for (let page = 0; page < MAX_LIST_PAGES; page++) {
      const qs = new URLSearchParams({ "list-type": "2", prefix, "max-keys": "1000" });
      if (token) qs.set("continuation-token", token);
      const res = await client.aws.fetch(`${client.base}?${qs.toString()}`, { method: "GET" });
      if (!res.ok) return { error: `list_failed ${res.status}` };
      const xml = await res.text();
      for (const block of xml.split("<Contents>").slice(1)) {
        const key = xmlValues(block, "Key")[0];
        if (!key) continue;
        const when = xmlValues(block, "LastModified")[0];
        const size = Number(xmlValues(block, "Size")[0] ?? "0");
        keys.push({ key, size: Number.isFinite(size) ? size : 0, lastModified: when ? Date.parse(when) : 0, slot });
      }
      const truncated = xmlValues(xml, "IsTruncated")[0] === "true";
      token = xmlValues(xml, "NextContinuationToken")[0] ?? "";
      if (!truncated || !token) break;
    }
    return keys;
  }

  // حذف مسارات من الحساب اللي عليهم فعلًا. الحساب بييجي من الجدول، مش من التخمين،
  // وبعد الحذف بيتحرر الحجز عشان المساحة ترجع للحساب.
  async function deleteB2(keys: string[]): Promise<{ deleted: number; failed: string[]; per_slot: Record<string, number> }> {
    const deletedPaths: string[] = [];
    const failed: string[] = [];
    const per_slot: Record<string, number> = {};
    const slotOf = new Map<string, number>();

    if (keys.length > 0) {
      const { data, error } = await admin.rpc("media_slots_for", { p_paths: keys });
      if (!error && Array.isArray(data)) {
        for (const row of data as { path?: string; slot?: number }[]) {
          if (typeof row?.path === "string" && typeof row?.slot === "number") slotOf.set(row.path, row.slot);
        }
      } else if (error) {
        console.log(JSON.stringify({ event: "media_slots_for_failed", error: error.message }));
      }
    }

    for (const key of keys) {
      const slot = slotOf.get(key) ?? DEFAULT_SLOT;
      const client = clients.get(slot);
      if (!client) {
        failed.push(key);
        continue;
      }
      const res = await client.aws.fetch(`${client.base}/${key}`, { method: "DELETE" });
      if (res.ok || res.status === 404) {
        deletedPaths.push(key);
        per_slot[String(slot)] = (per_slot[String(slot)] ?? 0) + 1;
      } else {
        failed.push(key);
      }
    }

    if (deletedPaths.length > 0) {
      const { error: relErr } = await admin.rpc("media_release_slots", { p_paths: deletedPaths });
      if (relErr) console.log(JSON.stringify({ event: "media_release_slots_failed", error: relErr.message }));
    }

    return { deleted: deletedPaths.length, failed, per_slot };
  }

  // ===== ٤) قياس الاستهلاك =====
  if (mode === "usage") {
    const MAX_OBJECT_BYTES = 50 * 1024 * 1024;
    const results: Record<string, unknown>[] = [];

    for (const acc of accounts) {
      const listed = await listB2(acc.slot, "");
      if ("error" in listed) {
        results.push({ slot: acc.slot, error: listed.error });
        continue;
      }
      const bytes = listed.reduce((sum, o) => sum + o.size, 0);
      const percent = Math.round((bytes / CAP_BYTES) * 10000) / 100;
      const alert = percent >= ALERT_PERCENT;
      const capReached = bytes >= CAP_BYTES;

      // حذف أي أوبجكت تعدّى حد نوعه (تحقق بعد الرفع، لأن presign مش بيفرض الحجم).
      // الحد 50MB لكل الأنواع (قرار المستخدم 2026-12-20)، مفيش استثناء بالامتداد.
      const overLimit = listed.filter((o) => o.size > MAX_OBJECT_BYTES).slice(0, MAX_PATHS);
      let oversizeDeleted = 0;
      if (overLimit.length > 0) {
        const r = await deleteB2(overLimit.map((o) => o.key));
        oversizeDeleted = r.deleted;
        console.log(JSON.stringify({ event: "b2_oversize_deleted", slot: acc.slot, count: r.deleted }));
      }

      await admin.from("b2_usage").insert({
        slot: acc.slot,
        bytes,
        objects: listed.length,
        cap_bytes: CAP_BYTES,
        percent,
        alert,
        cap_reached: capReached,
        oversize_deleted: oversizeDeleted,
      });

      // القياس الحقيقي بيصحّح عدّاد الحجز اللي media-upload-url بيختار بيه.
      const { error: usageErr } = await admin.rpc("media_set_usage", { p_slot: acc.slot, p_bytes: bytes });
      if (usageErr) console.log(JSON.stringify({ event: "media_set_usage_failed", slot: acc.slot, error: usageErr.message }));

      if (capReached) {
        console.log(JSON.stringify({ event: "b2_storage_cap_reached", slot: acc.slot, bytes, cap_bytes: CAP_BYTES }));
      } else if (alert) {
        console.log(JSON.stringify({ event: "b2_storage_alert_80", slot: acc.slot, bytes, percent }));
      }

      results.push({
        slot: acc.slot,
        bytes,
        objects: listed.length,
        cap_bytes: CAP_BYTES,
        percent,
        alert,
        cap_reached: capReached,
        oversize_deleted: oversizeDeleted,
      });
    }

    // الشكل القديم (حساب واحد) بيتحفظ في المستوى الأول لو فيه حساب واحد بس،
    // عشان أي حاجة بتقرا الرد القديم ماتتكسرش.
    if (results.length === 1 && !("error" in results[0])) return json({ mode: "usage", ...results[0], accounts: results });
    return json({ mode: "usage", accounts: results });
  }

  // ===== ٢) حذف مسارات محددة من B2 =====
  const b2Paths = Array.isArray(body?.b2_paths) ? body.b2_paths : null;
  if (b2Paths !== null) {
    const keys: string[] = [...new Set<string>(
      (b2Paths as unknown[]).filter((p: unknown): p is string => typeof p === "string" && p.length > 0 && !p.includes("..")),
    )].slice(0, MAX_PATHS);
    if (keys.length === 0) return json({ mode: "b2_paths", requested: 0, deleted: 0, failed: 0 });
    const r = await deleteB2(keys);
    return json({ mode: "b2_paths", requested: keys.length, deleted: r.deleted, failed: r.failed.length, per_slot: r.per_slot });
  }

  // ===== ٣-ب) مسح يتامى الحالات والأفاتار =====
  // بيقرا المسارات الحية من الداتابيز بنفسه: statuses.media_path وprofiles.avatar_url.
  // أي أوبجكت تحت status/ أو avatar/ أقدم من المدة ومش في القائمة = يتيم، بيتشال.
  if (mode === "status_sweep") {
    const hours = Number.isFinite(body?.older_than_hours) ? Math.max(Number(body.older_than_hours), 0) : 25;
    const cutoffTs = Date.now() - hours * 60 * 60 * 1000;
    const out: Record<string, unknown>[] = [];

    // قوائم المسارات الحية بتتقرا مرة واحدة من الداتابيز، وبتتستخدم لكل الحسابات.
    const liveByPrefix = new Map<string, Set<string> | { error: string }>();
    for (const prefix of ["status/", "avatar/"]) {
      const table = prefix === "status/" ? "statuses" : "profiles";
      const column = prefix === "status/" ? "media_path" : "avatar_url";
      const live = new Set<string>();
      const pageSize = 1000;
      let failed = false;
      for (let from = 0; ; from += pageSize) {
        const { data, error } = await admin
          .from(table).select(column).not(column, "is", null)
          .range(from, from + pageSize - 1);
        if (error) { liveByPrefix.set(prefix, { error: error.message }); failed = true; break; }
        for (const row of (data ?? []) as Record<string, unknown>[]) {
          const p = row[column];
          if (typeof p === "string" && p.length > 0) live.add(p);
        }
        if (!data || data.length < pageSize) break;
      }
      if (!failed) liveByPrefix.set(prefix, live);
    }

    for (const acc of accounts) {
      for (const prefix of ["status/", "avatar/"]) {
        const liveSet = liveByPrefix.get(prefix);
        if (!liveSet || !(liveSet instanceof Set)) {
          const err = liveSet && !(liveSet instanceof Set) ? liveSet.error : "live_paths_unavailable";
          out.push({ slot: acc.slot, prefix, error: err });
          continue;
        }
        const listed = await listB2(acc.slot, prefix);
        if ("error" in listed) { out.push({ slot: acc.slot, prefix, error: listed.error }); continue; }
        const live = liveSet;
        const orphans = listed
          .filter((o) => !live.has(o.key) && o.lastModified > 0 && o.lastModified < cutoffTs)
          .slice(0, MAX_PATHS);
        const del = await deleteB2(orphans.map((o) => o.key));
        out.push({
          slot: acc.slot,
          prefix,
          listed: listed.length,
          live: live.size,
          orphans: orphans.length,
          deleted: del.deleted,
          failed: del.failed.length,
        });
      }
    }
    return json({ mode: "status_sweep", older_than_hours: hours, results: out });
  }

  // ===== ٣) مسح يتامى B2 =====
  const olderThanDays = Number.isFinite(body?.older_than_days) ? Number(body.older_than_days) : 1;
  const cutoff = Date.now() - Math.max(olderThanDays, 1) * 24 * 60 * 60 * 1000;
  const live = new Set(
    (Array.isArray(body?.live_paths) ? body.live_paths : [])
      .filter((p: unknown): p is string => typeof p === "string" && p.length > 0),
  );

  const perAccount: Record<string, unknown>[] = [];
  let totalListed = 0;
  let totalOrphans = 0;
  let totalDeleted = 0;
  let totalFailed = 0;

  for (const acc of accounts) {
    const listed = await listB2(acc.slot, "chat/");
    if ("error" in listed) { perAccount.push({ slot: acc.slot, error: listed.error }); continue; }
    const orphans = listed
      .filter((o) => !live.has(o.key) && o.lastModified > 0 && o.lastModified < cutoff)
      .slice(0, MAX_PATHS);
    const r = await deleteB2(orphans.map((o) => o.key));
    totalListed += listed.length;
    totalOrphans += orphans.length;
    totalDeleted += r.deleted;
    totalFailed += r.failed.length;
    perAccount.push({
      slot: acc.slot,
      listed: listed.length,
      orphans: orphans.length,
      deleted: r.deleted,
      failed: r.failed.length,
    });
  }

  return json({
    mode: "b2_sweep",
    listed: totalListed,
    live: live.size,
    orphans: totalOrphans,
    deleted: totalDeleted,
    failed: totalFailed,
    accounts: perAccount,
  });
});
