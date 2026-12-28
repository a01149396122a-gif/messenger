// media-upload-start: بداية رفع مجزّأ قابل للاستكمال.
// بترجّع جلسة (file_id) + لينكات PUT موقّعة لكل جزء، والعميل بيرفع على B2
// مباشرة (مفيش بايتات بتعدي على الدالة).
// قطع 5 ميجا لأن B2 بيرفض أي جزء أقل من 5 ميجا غير الأخير.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};
const MB = 1024 * 1024;
const PART_SIZE = 5 * MB;
// حدود لكل نوع — نفس أرقام media-upload-url بالحرف.
const IMAGE_MAX = 15 * MB;
const AUDIO_MAX = 25 * MB;
const DOC_MAX = 50 * MB;
const TEXT_MAX = 5 * MB;
const VIDEO_MAX = 150 * MB;
const URL_TTL = 7200; // ساعتين — لينك PUT لملف مش المفروض يعيش يوم كامل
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
const ALLOWED = new Map([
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
const BY_EXT = new Map([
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
    event: "upload_start_rejected",
    reason,
    ...extra
  }));
  return json({
    error: reason,
    ...extra
  }, status);
}
function tag(xml, name) {
  const m = xml.match(new RegExp(`<${name}>([\\s\\S]*?)</${name}>`));
  return m ? m[1] : null;
}
// قراءة أسرار B2 بنفس ترتيب media-upload-url: `_1` الأول وبعدين الاسم القديم.
// القيمة الفاضية بتتخطّى، واللي ناقص بيرجّع "" عشان الهاندلر يرد 503 مفهوم
// بدل ما يرمي TypeError → 500.
function b2creds() {
  const read = (name)=>{
    for (const suffix of [
      "_1",
      ""
    ]){
      const value = (Deno.env.get(`${name}${suffix}`) ?? "").trim();
      if (value) return value;
    }
    return "";
  };
  return {
    endpoint: read("B2_ENDPOINT").replace(/\/+$/, ""),
    bucket: read("B2_BUCKET"),
    region: read("B2_REGION"),
    keyId: read("B2_KEY_ID"),
    appKey: read("B2_APP_KEY")
  };
}
Deno.serve(async (req)=>{
  if (req.method === "OPTIONS") return new Response("ok", {
    headers: {
      ...CORS
    }
  });
  if (req.method !== "POST") return json({
    error: "method_not_allowed"
  }, 405);
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
  if (!token) return json({
    error: "unauthorized"
  }, 401);
  let body;
  try {
    body = await req.json();
  } catch  {
    return json({
      error: "bad_json"
    }, 400);
  }
  const path = (body.path ?? "").replace(/^\/+/, "");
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
      path
    });
  }
  const declared = (body.content_type ?? "").split(";")[0].trim().toLowerCase();
  const ext = (fileName.split(".").pop() ?? "").toLowerCase();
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
  if (typeof body.size !== "number" || !Number.isFinite(body.size)) return reject("missing_size", 400, {
    mime
  });
  // نفس حد النوع من الجدول المشترك، مش سقف واحد لكل حاجة.
  const limit = ALLOWED.get(mime);
  if (body.size <= 0 || body.size > limit) {
    return reject("file_too_large", 413, {
      size: body.size,
      limit_bytes: limit
    });
  }
  const admin = createClient(Deno.env.get("SUPABASE_URL"), Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"), {
    auth: {
      autoRefreshToken: false,
      persistSession: false
    }
  });
  const { data: who, error: whoErr } = await admin.auth.getUser(token);
  if (whoErr || !who?.user) return json({
    error: "unauthorized"
  }, 401);
  const uid = who.user.id;
  const { data: allowed } = await admin.rpc("is_allowed", {
    p_user: uid
  });
  if (allowed !== true) return json({
    error: "invite_required"
  }, 403);
  if (ownerId !== uid) return reject("not_your_folder", 403, {
    uid
  });
  if (kind === "chat") {
    const { data: member } = await admin.from("chat_members").select("user_id").eq("chat_id", chatId).eq("user_id", uid).maybeSingle();
    if (!member) return reject("not_a_member", 403, {
      chat_id: chatId,
      uid
    });
  }
  // حد بدء الجلسات: 60 في الساعة لكل مستخدم.
  const { data: rateOk } = await admin.rpc("upload_start_rate_ok", {
    p_user: uid
  });
  if (rateOk !== true) return reject("rate_limited", 429, {
    retry_after_seconds: 60
  });
  // نفس نمط media-upload-url: الأسرار بقت بتتسمّى `_1`، والاسم القديم لسه مدعوم.
  // من غير ده AwsClient بياخد accessKeyId فاضي ويرمي TypeError → 500.
  const creds = b2creds();
  if (!creds.endpoint || !creds.bucket || !creds.region || !creds.keyId || !creds.appKey) {
    return json({
      error: "storage_not_configured"
    }, 503);
  }
  const endpoint = creds.endpoint;
  const bucket = creds.bucket;
  const aws = new AwsClient({
    accessKeyId: creds.keyId,
    secretAccessKey: creds.appKey,
    service: "s3",
    region: creds.region
  });
  const target = `${endpoint}/${bucket}/${path}`;
  const partCount = Math.max(1, Math.ceil(body.size / PART_SIZE));
  // 1) بدء الرفع المجزّأ
  const createRes = await aws.fetch(`${target}?uploads`, {
    method: "POST",
    headers: {
      "content-type": mime
    }
  });
  const createXml = await createRes.text();
  if (!createRes.ok) {
    console.log(JSON.stringify({
      event: "upload_start_b2_error",
      status: createRes.status,
      body: createXml.slice(0, 300)
    }));
    return json({
      error: "server_error"
    }, 502);
  }
  const uploadId = tag(createXml, "UploadId");
  if (!uploadId) {
    console.log(JSON.stringify({
      event: "upload_start_no_upload_id",
      body: createXml.slice(0, 300)
    }));
    return json({
      error: "server_error"
    }, 502);
  }
  // 2) جلسة في الداتابيز (file_id اللي العميل بيحتفظ بيه)
  const { data: sess, error: sessErr } = await admin.from("upload_sessions").insert({
    user_id: uid,
    path,
    content_type: mime,
    size_bytes: body.size,
    part_size: PART_SIZE,
    part_count: partCount,
    upload_id: uploadId
  }).select("id, expires_at").single();
  if (sessErr || !sess) {
    console.log(JSON.stringify({
      event: "upload_start_session_error",
      error: sessErr?.message ?? null
    }));
    await aws.fetch(`${target}?uploadId=${encodeURIComponent(uploadId)}`, {
      method: "DELETE"
    }).catch(()=>{});
    return json({
      error: "server_error"
    }, 500);
  }
  // 3) لينك PUT موقّع لكل جزء
  const parts = [];
  for(let n = 1; n <= partCount; n++){
    const signed = await aws.sign(`${target}?partNumber=${n}&uploadId=${encodeURIComponent(uploadId)}&X-Amz-Expires=${URL_TTL}`, {
      method: "PUT",
      aws: {
        signQuery: true
      }
    });
    parts.push({
      number: n,
      url: signed.url,
      headers: {
        "content-type": mime
      }
    });
  }
  return json({
    file_id: sess.id,
    path,
    part_size: PART_SIZE,
    part_count: partCount,
    parts,
    size: body.size,
    content_type: mime,
    expires_at: sess.expires_at
  });
});