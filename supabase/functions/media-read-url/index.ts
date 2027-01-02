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
//
// Batch mode (2026-12-31): `{paths: [...]}` (max 20) signs many objects in one
// invocation. Measured on build 341: one call takes ~1.1s end to end from a
// browser (server execution ~260-330ms per the dashboard logs; the rest is the
// gateway round trip and preflight). Six media bubbles on a chat open were six
// separate calls, each with its own OPTIONS + POST and four sequential internal
// round trips (auth.getUser → is_allowed → chat_members → media_slot_for).
//
// **Deploy order matters:** publish this function BEFORE the client build that
// sends `paths`. An old function answers a `paths` body with 400 bad_path, and
// the client then falls back to one call per path — correct, but slower than
// today (one extra failed request per batch window).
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

const MAX_BATCH_PATHS = 20;
/// `media_read_batch` بتاخد statement timeout على الدفعات الكبيرة (اتقاس ٣٢.٦ث
/// على n=8) والـworker بيتم قتله قبل ما يرجع أي رد — العميل بيشوف 546 ومفيش
/// استجابة خالص. نداءات أصغر + سقف زمني لكل نداء = الفنكشن بترجع دايمًا.
const BATCH_RPC_CHUNK = 6;
const BATCH_RPC_TIMEOUT_MS = 4000;

/// سباق بين وعد وسقف زمني. بيرجّع `fallback` لو الوعد اتأخر أو رفض —
/// الفنكشن بترجع رد ناقص بدل ما الـworker يتم قتله (546، مفيش رد خالص).
/// (المؤقت بيتمسح لما الوعد يحسم، فمفيش تايمرات معلّقة.)
function raceTimeout<T>(p: PromiseLike<T>, ms: number, fallback: T): Promise<T> {
  return new Promise<T>((resolve) => {
    const timer = setTimeout(() => resolve(fallback), ms);
    Promise.resolve(p).then(
      (v) => { clearTimeout(timer); resolve(v); },
      () => { clearTimeout(timer); resolve(fallback); },
    );
  });
}
/// أقصى حجم لجسم الطلب (بيتقرا قبل المصادقة).
const MAX_BODY_BYTES = 64 * 1024;

/// حساب التخزين اللي عليه الملف، لكل مسار — بكاش محدود العمر والحجم.
///
/// «المسار بيتكتب مرة واحدة وحسابه ما بيتغيّرش» **مش مضمون**: مسار اتمسح
/// واترفع تاني ممكن يقع على حساب تاني. كاش بلا صلاحية معناه لينك موقّع على
/// bucket غلط ← ٤٠٤ متكرر لحد ما الـisolate يتجدّد. فالصاحية قصيرة (نفس عمر
/// اللينك الموقّع)، وفيه سقف للمداخل عشان الذاكرة ما تنموش في isolate طويل.
const SLOT_TTL_MS = 15 * 60 * 1000;
const SLOT_CACHE_MAX = 2000;
type SlotEntry = { slot: number; at: number };
const slotCache = new Map<string, SlotEntry>();

function cachedSlot(path: string): number | null {
  const hit = slotCache.get(path);
  if (!hit) return null;
  if (Date.now() - hit.at > SLOT_TTL_MS) {
    slotCache.delete(path);
    return null;
  }
  return hit.slot;
}

function rememberSlot(path: string, slot: number): void {
  if (slotCache.size >= SLOT_CACHE_MAX && !slotCache.has(path)) {
    // Map بيحافظ على ترتيب الإدخال، فأول مفتاح هو الأقدم.
    const oldest = slotCache.keys().next();
    if (!oldest.done) slotCache.delete(oldest.value);
  }
  slotCache.set(path, { slot, at: Date.now() });
}

type AuthResult =
  | { ok: true; admin: any; uid: string }
  | { ok: false; response: Response };

/// مصادقة واحدة مشتركة بين المسار الفردي ومسار الدفعة: توكن صالح، حساب
/// مفعّل. أي فشل بيرجع الرد الجاهز بنفس الأكواد اللي العميل بيعرفها.
async function authenticate(req: Request, opts?: { skipAllowed?: boolean }): Promise<AuthResult> {
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
  if (!token) return { ok: false, response: json({ error: "not_signed_in" }, 401) };

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: who } = await admin.auth.getUser(token);
  const uid = who?.user?.id;
  if (!uid) return { ok: false, response: json({ error: "not_signed_in" }, 401) };
  // الحساب لازم يكون مفعّل (مش مجرد مسجّل).
  //
  // في وضع الدفعة الفحص ده بيتأجّل لنتيجة `media_read_batch` نفسها: الدالة
  // بترجّع عمود `allowed` محسوب بـ`is_allowed` جوّاها، فالنداء المنفصل هنا
  // كان رحلة شبكة زيادة لنفس الجواب. لو نداء الدفعة فشل، `serveBatch`
  // بيرجع يسأل `is_allowed` صريح — الفحص مايتشالش أبدًا.
  if (!opts?.skipAllowed) {
    const { data: allowedFlag } = await admin.rpc("is_allowed", { p_user: uid });
    if (allowedFlag !== true) {
      return { ok: false, response: json({ error: "invite_required" }, 403) };
    }
  }
  return { ok: true, admin, uid };
}

type BatchItem = {
  path: string;
  kind: string;
  chatId: string;
  ownerId: string;
};

/// لينك موقّع لعدد مسارات في نداء واحد.
///
/// نفس قواعد المسار الفردي بالحرف (شكل المسار، العضوية أو رسالة محوّلة،
/// صورة الحالة، حساب التخزين)، بس العضوية بتتسأل مرة واحدة لكل المحادثات
/// اللي في الدفعة بدل نداء لكل مسار. أي مسار فاشل بيرجع `error` خاص بيه
/// في مكانه، والباقي بيكمّل.
async function serveBatch(admin: any, uid: string, rawPaths: string[]): Promise<Response> {
  const results: Array<Record<string, unknown>> = [];
  const items: BatchItem[] = [];
  const seen = new Set<string>();

  for (const raw of rawPaths) {
    const parsed = parseObjectPath(raw);
    if (!parsed.ok) {
      results.push({ path: raw, error: "bad_path", reason: parsed.reason });
      continue;
    }
    if (seen.has(parsed.path)) continue;
    seen.add(parsed.path);
    const seg = parsed.seg;
    const kind = seg[0];
    let chatId = "", ownerId = "";
    if (kind === "chat" && seg.length === 4 && seg[1] && seg[2] && seg[3]) {
      chatId = seg[1]; ownerId = seg[2];
    } else if ((kind === "status" || kind === "avatar") && seg.length === 3 && seg[1] && seg[2]) {
      ownerId = seg[1];
    } else {
      results.push({ path: parsed.path, error: "bad_path", reason: "unknown_shape" });
      continue;
    }
    items.push({ path: parsed.path, kind, chatId, ownerId });
  }

  const nowIso = new Date().toISOString();

  // نداء واحد لقاعدة البيانات: slot + readable لكل مسار مدعوم (chat/avatar).
  // لو النداء نفسه فشل أو رجّع خطأ، batchMap بيفضل null وكل مسار بيمشي على
  // مساره القديم (عضوية + media_slot_for) — الدالة المساعدة ما تكسرش الرفع
  // لو وقعت. المسارات اللي `supported = false` (status وأي شكل مش مدعوم)
  // بتاخد نفس المسار القديم كمان، بنفس الكود.
  let batchMap: Map<string, { slot: number | null; supported: boolean; readable: boolean | null; allowed: boolean | null }> | null = null;
  // نداء واحد لكل BATCH_RPC_CHUNK مسار بدل نداء ضخم واحد.
  let degraded = false;
  const allPaths = items.map((item) => item.path);
  const chunkPaths: string[][] = [];
  for (let i = 0; i < allPaths.length; i += BATCH_RPC_CHUNK) {
    chunkPaths.push(allPaths.slice(i, i + BATCH_RPC_CHUNK));
  }
  try {
    for (const chunk of chunkPaths) {
      try {
        const { data, error } = await raceTimeout<any>(
          admin.rpc("media_read_batch", { p_uid: uid, p_paths: chunk }),
          BATCH_RPC_TIMEOUT_MS,
          { data: null, error: { message: `timeout_${BATCH_RPC_TIMEOUT_MS}ms` } },
        );
        if (error) {
          degraded = true;
          console.log(JSON.stringify({ event: "media_read_batch_failed", n: chunk.length, error: error.message }));
          continue;
        }
        if (Array.isArray(data)) {
          if (!batchMap) batchMap = new Map();
          for (const row of data) {
            if (!row || typeof row.path !== "string") continue;
            batchMap.set(row.path, {
              slot: typeof row.slot === "number" ? row.slot : null,
              supported: row.supported === true,
              readable: row.readable === true ? true : row.readable === false ? false : null,
              allowed: row.allowed === true ? true : row.allowed === false ? false : null,
            });
          }
        }
      } catch (error) {
        degraded = true;
        console.log(JSON.stringify({ event: "media_read_batch_threw", n: chunk.length, error: String(error) }));
      }
    }
  } catch (error) {
    degraded = true;
    console.log(JSON.stringify({ event: "media_read_batch_setup_threw", error: String(error) }));
    batchMap = null;
  }

  // الحساب المفعّل: نفس فحص `is_allowed` اللي اتخطّى في `authenticate`،
  // بس من نتيجة الدفعة نفسها (`allowed` مشتركة لكل الصفوف). مفيش صفوف ⇒
  // الجواب مش معروف، فبنسأل صريح بدل ما نفترض.
  // fail-closed: أي صف بقيمة غير true (false أو null) = مرفوض. مفيش اعتماد على «المفروض».
  if (batchMap && batchMap.size > 0) {
    let anyRow = false;
    for (const row of batchMap.values()) {
      anyRow = true;
      if (row.allowed !== true) return json({ error: "invite_required" }, 403);
    }
    if (!anyRow) {
      const { data: allowedFlag } = await admin.rpc("is_allowed", { p_user: uid });
      if (allowedFlag !== true) return json({ error: "invite_required" }, 403);
    }
  } else {
    const { data: allowedFlag } = await admin.rpc("is_allowed", { p_user: uid });
    if (allowedFlag !== true) return json({ error: "invite_required" }, 403);
  }

  // العضوية: لو الدفعة غطّت كل المسارات، `readable` جايّة منها بنفس القاعدة
  // بالحرف (عضو المحادثة أو رسالة حيّة بالمسار) — فمفيش استعلام تاني.
  // الاستعلام بيفضل للمسارات اللي الدفعة ما غطّتهاش (status، أو الدفعة فشلت).
  const chatIds = [...new Set(items.filter((item) => item.kind === "chat" && item.chatId).map((item) => item.chatId))];
  const batchCoversAll = !!batchMap && items.every((item) => batchMap!.get(item.path)?.supported === true);
  const memberChats = new Set<string>();
  if (chatIds.length > 0 && !batchCoversAll) {
    const { data: rows } = await admin
      .from("chat_members").select("chat_id").eq("user_id", uid).in("chat_id", chatIds);
    for (const row of Array.isArray(rows) ? rows : []) {
      if (typeof row.chat_id === "string") memberChats.add(row.chat_id);
    }
  }

  // كل مسار بيتحل **بالتوازي** مش واحد ورا التاني: `media_slot_for` نداء قاعدة
  // لكل مسار، ولو مشيوا متتاليين الدفعة بتدفع نفس الزمن اللي كانت بتدفعه
  // النداءات المنفصلة. التوازي هو اللي بيحوّل المكسب من «شيلنا preflights»
  // لـ«شيلنا الرحلات نفسها».
  // صورة البروفايل: قرار الخصوصية لكل مالك على حدة — نداء واحد لكل مالك
  // (مش لكل مسار) وبالتوازي مع باقي الشغل. القرار في الداتابيز
  // (`can_see_profile_field_for`) لأن `can_see_profile_field` بتقرا auth.uid()
  // والنداء هنا بـservice_role.
  const avatarOwners = [...new Set(items.filter((i) => i.kind === "avatar" && i.ownerId && i.ownerId !== uid).map((i) => i.ownerId))];
  const avatarAllowed = new Map<string, boolean>();
  await Promise.all(avatarOwners.map(async (owner) => {
    const { data: canSee, error: seeErr } = await admin.rpc("can_see_profile_field_for", {
      p_viewer: uid, p_owner: owner, p_field: "profile_photo",
    });
    if (seeErr) {
      console.log(JSON.stringify({ event: "avatar_privacy_failed", owner, error: seeErr.message }));
      avatarAllowed.set(owner, false);
      return;
    }
    avatarAllowed.set(owner, canSee === true);
  }));

  const resolved = await Promise.all(items.map(async (item) => {
    // مسار مدعوم (chat/avatar) والنتيجة جاهزة من النداء الواحد: readable
    // هي القرار، ومفيش أي استعلام عضوية تاني.
    const fromBatch = batchMap?.get(item.path);
    if (fromBatch?.supported === true) {
      if (fromBatch.readable !== true) return { path: item.path, error: "not_a_member" };
    } else if (item.kind === "chat" && !memberChats.has(item.chatId)) {
      const forwarded = await hasLiveMessageForPath(admin, uid, item.path);
      if (!forwarded) return { path: item.path, error: "not_a_member" };
    }

    if (item.kind === "status") {
      const { data: st } = await admin
        .from("statuses").select("id")
        .eq("media_path", item.path).eq("user_id", item.ownerId)
        .gt("expires_at", nowIso).limit(1).maybeSingle();
      if (!st) return { path: item.path, error: "status_not_found" };
      if (uid !== item.ownerId) {
        const { data: canSee } = await admin.rpc("can_see_status_for", { p_viewer: uid, p_author: item.ownerId });
        if (canSee !== true) return { path: item.path, error: "not_allowed" };
      }
    }

    // صورة البروفايل: صاحبها اللي مخبّيها لازم تمنع حتى لو حد معاه المسار.
    if (item.kind === "avatar" && item.ownerId !== uid && avatarAllowed.get(item.ownerId) !== true) {
      return { path: item.path, error: "not_allowed" };
    }

    let slot = DEFAULT_SLOT;
    if (fromBatch?.supported === true && typeof fromBatch.slot === "number") {
      slot = fromBatch.slot;
    } else {
    const cached = cachedSlot(item.path);
    if (cached !== null) {
      slot = cached;
    } else {
      const { data: slotRow, error: slotErr } = await admin.rpc("media_slot_for", { p_path: item.path });
      if (slotErr) {
        console.log(JSON.stringify({ event: "media_slot_lookup_failed", path: item.path, error: slotErr.message }));
        return { path: item.path, error: "slot_lookup_failed" };
      }
      if (typeof slotRow === "number") slot = slotRow;
      rememberSlot(item.path, slot);
    }
    }

    const signWith = async (slotNo: number) => {
      const creds = credsFor(slotNo);
      if (!creds) throw new Error("storage_not_configured");
      return await awsFor(creds).sign(`${baseFor(creds)}/${item.path}?X-Amz-Expires=${TTL_SECONDS}`, {
        method: "GET",
        aws: { signQuery: true },
      });
    };

    let signed: { url: string } | null = null;
    try {
      signed = await signWith(slot);
    } catch (error) {
      const reason = String(error);
      if (reason.includes("storage_not_configured")) {
        return { path: item.path, error: "storage_not_configured", slot };
      }
      // فشل التوقيع: الكاش ممكن يكون بايت (مسار اتمسح واترفع تاني على حساب
      // تاني). بنمسح المدخل، بنقرا الـslot من القاعدة من جديد، وبنحاول مرة
      // واحدة بس — مش حلقة.
      slotCache.delete(item.path);
      try {
        const retry = await admin.rpc("media_slot_for", { p_path: item.path });
        if (!retry.error) {
          const fresh = typeof retry.data === "number" ? retry.data : DEFAULT_SLOT;
          rememberSlot(item.path, fresh);
          slot = fresh;
          signed = await signWith(fresh);
        }
      } catch (_) {
        // هنسقط للخطأ تحت
      }
      if (signed === null) {
        console.log(JSON.stringify({ event: "media_sign_failed", path: item.path, error: reason }));
        return { path: item.path, error: "sign_failed" };
      }
    }

    if (signed === null) {
      return { path: item.path, error: "sign_failed" };
    }
    return {
      path: item.path,
      provider: "b2",
      method: "GET",
      key: item.path,
      url: signed.url,
      expires_at: new Date(Date.now() + TTL_SECONDS * 1000).toISOString(),
    };
  }));

  results.push(...resolved);
  // 200 مع نتايج ناقصة أحسن من 546 من غير أي رد.
  return json({ results, degraded });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  // الجسم بيتقرأ قبل المصادقة: وضع الدفعة بيتخطى نداء `is_allowed` المنفصل
  // (شوف `authenticate`)، ومحتاجين نعرف دفعة ولا مسار فردي قبل النداء.
  // سقف الحجم قبل أي تحليل: الجسم بيتقرا قبل المصادقة، فطلب مجهول بجسم كبير
  // مايكلّفش تحليل. الفحص على الهيدر الأول (رخيص) وبعدين على البايتات نفسها.
  const declaredLen = Number(req.headers.get("content-length") ?? "");
  if (Number.isFinite(declaredLen) && declaredLen > MAX_BODY_BYTES) {
    return json({ error: "payload_too_large", max: MAX_BODY_BYTES }, 413);
  }
  let rawBody = "";
  try { rawBody = await req.text(); } catch { return json({ error: "bad_body" }, 400); }
  if (rawBody.length > MAX_BODY_BYTES) {
    return json({ error: "payload_too_large", max: MAX_BODY_BYTES }, 413);
  }
  let body: { path?: string; paths?: unknown };
  try { body = JSON.parse(rawBody); } catch { return json({ error: "bad_json" }, 400); }

  const auth = await authenticate(req, { skipAllowed: Array.isArray(body.paths) });
  if (!auth.ok) return auth.response;
  const { admin, uid } = auth;

  // ===== وضع الدفعة =====
  // فتحة محادثة فيها ميديا كانت بتعمل نداء لكل ملف (اتقاس على 341:
  // ٨ نداءات، من ٦٥٧ لـ٢٤٦٨ مللي للواحد). نفس الفحوصات بالحرف، بس
  // المصادقة وفحص العضوية مرة واحدة للمجموعة، والفشل معزول لكل مسار:
  // مسار فاشل مايفشّلش الباقي.
  // اللي بيتوفّر: getUser + is_allowed + عضوية كل المحادثات. اللي لسه لكل
  // مسار: media_slot_for (نداء قاعدة) والتوقيع (كريبتو محلي).
  if (Array.isArray(body.paths)) {
    const paths = body.paths.filter((p): p is string => typeof p === "string");
    if (paths.length === 0) return json({ error: "bad_path", reason: "empty" }, 400);
    if (paths.length > MAX_BATCH_PATHS) {
      return json({ error: "too_many_paths", max: MAX_BATCH_PATHS }, 400);
    }
    try {
      return await serveBatch(admin, uid, paths);
    } catch (error) {
      // أي انفجار غير متوقع: رد 200 بالمسارات نفسها وdegraded بدل ما الـworker يموت.
      console.log(JSON.stringify({ event: "batch_failed", n: paths.length, error: String(error) }));
      return json({ results: paths.map((p) => ({ path: p, error: "degraded" })), degraded: true });
    }
  }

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

  if (kind === "avatar" && uid !== ownerId) {
    // صورة البروفايل: صاحبها اللي مخبّيها لازم تمنع حتى لو حد معاه المسار.
    const { data: canSee, error: seeErr } = await admin.rpc("can_see_profile_field_for", {
      p_viewer: uid, p_owner: ownerId, p_field: "profile_photo",
    });
    if (seeErr) {
      console.log(JSON.stringify({ event: "avatar_privacy_failed", path, error: seeErr.message }));
      return json({ error: "not_allowed" }, 403);
    }
    if (canSee !== true) return json({ error: "not_allowed" }, 403);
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
