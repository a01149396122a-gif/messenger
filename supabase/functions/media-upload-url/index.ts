// media-upload-url: a short-lived presigned PUT for one object.
// Caller identity comes only from their Supabase JWT. They must be a member of the chat in
// the path, and the path's user segment must be their own id. Path shape is unchanged:
// chat/<chat_id>/<user_id>/<file>.
//
// Security (2026-12-20, tightened 2026-12-22): only allowlisted mime types get a link (415
// otherwise), the declared size must fit the per-type limit (413 otherwise), and every
// rejection is logged. The declared size is only a first gate — the signed PUT pins
// Content-Type, and media-verify re-checks the real object size against the same per-type
// limit from ../_shared/media_limits.ts and deletes + releases the slot when it is over.
//
// Multi-account (2026-12-21): the object lands on one of several B2 accounts. The account is
// reserved in public.media_storage_objects before the link is signed, so reads and deletes
// always know where the file is. The object key never changes shape.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";
// ===== media_limits.ts inlined (single-file function: no shared module across functions) =====
// Shared media limits and object-key rules.
//
// One table, one source of truth. The upload gate (media-upload-url) and the
// post-upload check (media-verify) must agree on the limit for a given file:
// before this file existed the upload used per-type limits while verify applied
// one flat 150MB ceiling to everything, so a 149MB "text/plain" passed both.
//
// The limit is keyed by mime type; verify only knows the object key, so it goes
// through the extension map to the same number.
export const MB = 1024 * 1024;
export const IMAGE_MAX = 15 * MB;
export const AUDIO_MAX = 25 * MB;
export const DOC_MAX = 50 * MB;
export const TEXT_MAX = 5 * MB;
export const VIDEO_MAX = 150 * MB;
/// Widest limit we accept anywhere. Used only when verify sees an extension it
/// does not know (legacy objects written before the map covered everything).
export const UNKNOWN_MAX = VIDEO_MAX;
export const LIMITS = new Map([
  [
    "image/jpeg",
    IMAGE_MAX
  ],
  [
    "image/png",
    IMAGE_MAX
  ],
  [
    "image/webp",
    IMAGE_MAX
  ],
  [
    "image/gif",
    IMAGE_MAX
  ],
  [
    "audio/mp4",
    AUDIO_MAX
  ],
  [
    "audio/aac",
    AUDIO_MAX
  ],
  [
    "audio/ogg",
    AUDIO_MAX
  ],
  [
    "audio/mpeg",
    AUDIO_MAX
  ],
  [
    "application/pdf",
    DOC_MAX
  ],
  [
    "application/msword",
    DOC_MAX
  ],
  [
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    DOC_MAX
  ],
  [
    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    DOC_MAX
  ],
  [
    "text/plain",
    TEXT_MAX
  ],
  [
    "video/mp4",
    VIDEO_MAX
  ],
  [
    "video/quicktime",
    VIDEO_MAX
  ],
  [
    "video/x-m4v",
    VIDEO_MAX
  ],
  [
    "video/webm",
    VIDEO_MAX
  ]
]);
export const BY_EXT = new Map([
  [
    "jpg",
    "image/jpeg"
  ],
  [
    "jpeg",
    "image/jpeg"
  ],
  [
    "png",
    "image/png"
  ],
  [
    "webp",
    "image/webp"
  ],
  [
    "gif",
    "image/gif"
  ],
  [
    "m4a",
    "audio/mp4"
  ],
  [
    "aac",
    "audio/aac"
  ],
  [
    "ogg",
    "audio/ogg"
  ],
  [
    "mp3",
    "audio/mpeg"
  ],
  [
    "pdf",
    "application/pdf"
  ],
  [
    "doc",
    "application/msword"
  ],
  [
    "docx",
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
  ],
  [
    "xlsx",
    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
  ],
  [
    "txt",
    "text/plain"
  ],
  [
    "mp4",
    "video/mp4"
  ],
  [
    "mov",
    "video/quicktime"
  ],
  [
    "m4v",
    "video/x-m4v"
  ],
  [
    "webm",
    "video/webm"
  ]
]);
/// Byte limit for a declared mime type, or null when the type is not allowed.
export function limitForMime(mime) {
  return LIMITS.get(mime.toLowerCase()) ?? null;
}
/// Byte limit for an object key's extension, or null when the extension is unknown.
export function limitForExt(ext) {
  const mime = BY_EXT.get(ext.toLowerCase());
  if (!mime) return null;
  return LIMITS.get(mime) ?? null;
}
/// الامتداد من آخر نقطة بس. `split(".").pop()` كان بيرجّع الاسم نفسه لما مفيش
/// نقطة ("mp4" → "mp4"، يعني ملف اسمه mp4 كان بيتحسب فيديو)، و"file." كان
/// بيرجّع "". نقطة في الأول (ملف مخفي) مش امتداد.
export function extOf(fileName) {
  const dot = fileName.lastIndexOf(".");
  if (dot <= 0 || dot === fileName.length - 1) return "";
  return fileName.slice(dot + 1).toLowerCase();
}
// `?` and `#` would end the path early inside a signed URL, `%` would make a
// second decoding round ambiguous, `\` and control characters never belong in a
// key, and a `..`/`.` segment lets one object key address another prefix.
const FORBIDDEN = /[?#%\\\u0000-\u001f\u007f]/;
export function safeKeyPath(raw) {
  // المدخل بييجي من JSON، يعني ممكن يكون رقم أو أوبجكت: `123.replace` كان بيرمي
  // استثناء غير متوقع → 500 بدل 400.
  if (raw === undefined || raw === null) return {
    ok: false,
    reason: "empty"
  };
  if (typeof raw !== "string") return {
    ok: false,
    reason: "bad_type"
  };
  const path = raw.replace(/^\/+/, "");
  if (!path) return {
    ok: false,
    reason: "empty"
  };
  if (path.length > 512) return {
    ok: false,
    reason: "too_long"
  };
  if (FORBIDDEN.test(path)) return {
    ok: false,
    reason: "forbidden_char"
  };
  for (const segment of path.split("/")){
    if (!segment) return {
      ok: false,
      reason: "empty_segment"
    };
    if (segment === "." || segment === "..") return {
      ok: false,
      reason: "dot_segment"
    };
  }
  return {
    ok: true,
    path
  };
}
// ===== end media_limits.ts =====
// the original import aliased LIMITS as ALLOWED; keep the local name.
const ALLOWED = LIMITS;
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};
const TTL_SECONDS = 900;
// ===== حسابات التخزين (توزيع الرفع على أكتر من حساب B2) =====
// كل حساب له مفاتيحه ودلوه وبكته. الحساب الأول بيقرا الأسماء القديمة
// (B2_KEY_ID … ) عشان مفيش سر قايم يتغير؛ التاني والتالت بزيادة `_2` و`_3`.
const DEFAULT_SLOT = 1;
const SLOTS = [
  1,
  2,
  3
];
// سقف ناعم لكل حساب: B2 بيدي ١٠ جيجا مجانًا لكل حساب، ونسيب هامش أمان.
const ACCOUNT_CAP_BYTES = Number(Deno.env.get("MEDIA_ACCOUNT_CAP_BYTES") ?? "") || 9_500_000_000;
function credsFor(slot) {
  // الحساب الأول بيقرا `_1` الأول وبعدين الاسم القديم من غير لاحقة، عشان
  // الانتقال لتسمية موحّدة (B2_KEY_ID_1 …) مايتطلبش تغيير لحظي للأسرار.
  const suffixes = slot === 1 ? [
    "_1",
    ""
  ] : [
    `_${slot}`
  ];
  const read = (name)=>{
    for (const suffix of suffixes){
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
  return {
    slot,
    endpoint,
    bucket,
    region,
    keyId,
    appKey
  };
}
function awsFor(creds) {
  return new AwsClient({
    accessKeyId: creds.keyId,
    secretAccessKey: creds.appKey,
    service: "s3",
    region: creds.region
  });
}
function baseFor(creds) {
  return `${creds.endpoint}/${creds.bucket}`;
}
// حدود مسارات الحالة والأفاتار: صور بس.
const AVATAR_MIME = new Set([
  "image/jpeg",
  "image/png"
]);
const STATUS_MIME = new Set([
  "image/jpeg",
  "image/png",
  "image/webp",
  "image/gif",
  "video/mp4",
  "video/quicktime",
  "video/x-m4v",
  "video/webm"
]);
// الحدود لكل نوع والـmime↔ext في `../_shared/media_limits.ts` — نفس الجدول
// اللي media-verify بيستخدمه، عشان البوابتين ما يختلفوش تاني.
function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS,
      "Content-Type": "application/json"
    }
  });
}
function reject(reason, status, extra = {}) {
  console.log(JSON.stringify({
    event: "media_upload_rejected",
    reason,
    ...extra
  }));
  return json({
    error: reason,
    ...extra
  }, status);
}
Deno.serve(async (req)=>{
  if (req.method === "OPTIONS") return new Response("ok", {
    headers: CORS
  });
  if (req.method !== "POST") return json({
    error: "method_not_allowed"
  }, 405);
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
  if (!token) return json({
    error: "not_signed_in"
  }, 401);
  let body;
  try {
    body = await req.json();
  } catch  {
    return json({
      error: "bad_json"
    }, 400);
  }
  // المسار جزء من مفتاح B2 وجزء من لينك موقّع: `?` و`#` و`%` و`..` مرفوضين.
  const checked = safeKeyPath(body.path);
  if (!checked.ok) return reject("bad_path", 400, {
    reason: checked.reason
  });
  const path = checked.path;
  // مسارات مقبولة: chat/<chat_id>/<uid>/<file> · status/<uid>/<file> · avatar/<uid>/<file>
  const seg = path.split("/");
  const kind = seg[0];
  let chatId = "", ownerId = "", fileName = "";
  if (kind === "chat" && seg.length === 4 && seg[1] && seg[2] && seg[3]) {
    chatId = seg[1];
    ownerId = seg[2];
    fileName = seg[3];
  } else if ((kind === "status" || kind === "avatar") && seg.length === 3 && seg[1] && seg[2]) {
    ownerId = seg[1];
    fileName = seg[2];
  } else {
    return reject("bad_path", 400, {
      expected: "chat/<chat_id>/<user_id>/<file> · status/<uid>/<file> · avatar/<uid>/<file>"
    });
  }
  // النوع: من الكلاينت لو بعته، وإلا من الامتداد (عشان الكلاينت القديم).
  // المدخل من JSON ممكن يكون رقم أو أوبجكت، فبنفحصه قبل `.split`.
  if (body.content_type !== undefined && body.content_type !== null && typeof body.content_type !== "string") {
    return reject("bad_content_type", 400, {
      got: typeof body.content_type
    });
  }
  const declared = (typeof body.content_type === "string" ? body.content_type : "").split(";")[0].trim().toLowerCase();
  const ext = extOf(fileName);
  // قائمة الأنواع حسب المسار: الأفاتار صور بس، الحالة صور بس، الشات كل الأنواع.
  const allowedSet = kind === "avatar" ? AVATAR_MIME : kind === "status" ? STATUS_MIME : ALLOWED;
  const mime = allowedSet.has(declared) ? declared : BY_EXT.get(ext) ?? "";
  if (!mime || !allowedSet.has(mime)) {
    return reject("unsupported_type", 415, {
      got: declared || ext || "unknown",
      allowed: [
        ...allowedSet.keys()
      ]
    });
  }
  // الحد من الجدول المشترك (نفس أرقام media-verify).
  const limit = limitForMime(mime);
  // الحجم جزء إلزامي من العقد: من غير size مفيش لينك.
  if (typeof body.size !== "number" || !Number.isFinite(body.size)) {
    return reject("missing_size", 400, {
      mime,
      limit_bytes: limit
    });
  }
  if (body.size <= 0 || body.size > limit) {
    return reject("file_too_large", 413, {
      size: body.size,
      limit_bytes: limit,
      mime
    });
  }
  const declaredSize = body.size;
  const admin = createClient(Deno.env.get("SUPABASE_URL"), Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"), {
    auth: {
      autoRefreshToken: false,
      persistSession: false
    }
  });
  const { data: who } = await admin.auth.getUser(token);
  const uid = who?.user?.id;
  if (!uid) return json({
    error: "not_signed_in"
  }, 401);
  // الحساب لازم يكون مفعّل (مش مجرد مسجّل).
  const { data: allowedFlag } = await admin.rpc("is_allowed", {
    p_user: uid
  });
  if (allowedFlag !== true) return json({
    error: "invite_required"
  }, 403);
  if (uid !== ownerId) return reject("not_your_folder", 403, {
    uid
  });
  // العضوية بتتطلب في مسار الشات بس؛ مسارات الحالة والأفاتار مالهاش شات.
  if (kind === "chat") {
    const { data: member } = await admin.from("chat_members").select("user_id").eq("chat_id", chatId).eq("user_id", uid).maybeSingle();
    if (!member) return reject("not_a_member", 403, {
      chat_id: chatId,
      uid
    });
  }
  // ===== اختيار الحساب =====
  // الحجز بيحصل قبل التوقيع: لو كل الحسابات وصلت السقف، مفيش لينك بيتولد،
  // والعميل بيترجم 403 storage_cap_exceeded لنفس رسالة "مساحة التخزين خلصت".
  let slot = DEFAULT_SLOT;
  let reserved = false;
  // الحسابات اللي ليها مفاتيح بس. حساب لسه مااتعملش مايتحجزش له، وإلا الرفع
  // بيرجع للحساب الأول كل مرة.
  const configuredSlots = SLOTS.filter((candidate)=>credsFor(candidate) !== null);
  const { data: slotRow, error: slotErr } = await admin.rpc("media_reserve_slot", {
    p_path: path,
    p_bytes: declaredSize,
    p_cap: ACCOUNT_CAP_BYTES,
    p_slots: configuredSlots
  });
  if (!slotErr) {
    if (slotRow === null) {
      return reject("storage_cap_exceeded", 403, {
        cap_bytes: ACCOUNT_CAP_BYTES
      });
    }
    if (typeof slotRow === "number") {
      slot = slotRow;
      reserved = true;
    }
  } else {
    // جدول الحسابات مش جاهز (الترحيل لسه ما اتطبقش): بنكمل على الحساب الأول
    // زي ما كان بيحصل قبل التوزيع، عشان الرفع مايقفش بسبب التوزيع نفسه.
    console.log(JSON.stringify({
      event: "media_reserve_failed",
      error: slotErr.message,
      path
    }));
  }
  let creds = credsFor(slot);
  if (!creds) {
    // حساب مختار من غير مفاتيح: بنرجع للأول بدل ما نرمي لينك مش قابل للاستخدام.
    console.log(JSON.stringify({
      event: "media_slot_not_configured",
      slot,
      path
    }));
    if (reserved) await admin.rpc("media_release_slot", {
      p_path: path
    });
    reserved = false;
    slot = DEFAULT_SLOT;
    creds = credsFor(DEFAULT_SLOT);
  }
  if (!creds) return reject("storage_not_configured", 503, {});
  const aws = awsFor(creds);
  const target = `${baseFor(creds)}/${path}`;
  // Content-Type مثبّت في التوقيع: البايتات لازم تتبعت بالنوع اللي اتوافق عليه،
  // ولو الكلاينت بعت نوع تاني B2 بيرفض الـPUT. الحجم مايتثبّتش في لينك موقّع
  // (مش جزء من SignedHeaders)، فالحجم بيتفرض في media-verify بنفس الحد.
  // allHeaders: true ضروري — في وضع signQuery لوحده aws4fetch بيوقّع `host`
  // بس وبيهمل الهيدرز اللي بنمررها، فاللينك كان بيطلع من غير تثبيت نوع.
  const signed = await aws.sign(`${target}?X-Amz-Expires=${TTL_SECONDS}`, {
    method: "PUT",
    headers: {
      "content-type": mime
    },
    aws: {
      signQuery: true,
      allHeaders: true
    }
  });
  return json({
    provider: "b2",
    method: "PUT",
    key: path,
    url: signed.url,
    content_type: mime,
    max_bytes: limit,
    storage_slot: slot,
    expires_at: new Date(Date.now() + TTL_SECONDS * 1000).toISOString()
  });
});