// media-upload-cancel: إلغاء رفع مجزّأ وسحب الأجزاء من B2.
// من غيرها كل إلغاء بيسيب large file معلّق بياخد مساحة.
//
// مسارين للنداء:
//   ١) مستخدم: Authorization: Bearer <jwt> — بيلغي جلساته بس (sess.user_id = uid).
//   ٢) سيرفر (كرون تنضيف الجلسات المعلّقة): x-webhook-secret — بيلغي جلسة
//      موجودة بالـfile_id بس. مفيش أي معامل تاني، ومفيش وصول لغير
//      upload_sessions + B2. نفس سر media-delete (PUSH_WEBHOOK_SECRET).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-webhook-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};
const WEBHOOK_SECRET = Deno.env.get("PUSH_WEBHOOK_SECRET") ?? "";
function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS,
      "Content-Type": "application/json"
    }
  });
}
// مقارنة بوقت ثابت: بنقارن بصمة SHA-256 مش النص نفسه، عشان طول السر
// مايتسربش من زمن المقارنة.
async function sameSecret(a, b) {
  const enc = new TextEncoder();
  const [ha, hb] = await Promise.all([
    crypto.subtle.digest("SHA-256", enc.encode(a)),
    crypto.subtle.digest("SHA-256", enc.encode(b))
  ]);
  const va = new Uint8Array(ha), vb = new Uint8Array(hb);
  let diff = 0;
  for(let i = 0; i < va.length; i++)diff |= va[i] ^ vb[i];
  return diff === 0;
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
  const secretHeader = req.headers.get("x-webhook-secret") ?? "";
  const serverMode = secretHeader.length > 0;
  // مسار السيرفر: السر بيتفحص قبل أي شغل، والخطأ 401 من غير أي تفاصيل.
  if (serverMode) {
    if (WEBHOOK_SECRET.length < 24) return json({
      error: "webhook secret missing or short"
    }, 500);
    if (!await sameSecret(secretHeader, WEBHOOK_SECRET)) return json({
      error: "unauthorized"
    }, 401);
  } else if (!token) {
    return json({
      error: "unauthorized"
    }, 401);
  }
  let body;
  try {
    body = await req.json();
  } catch  {
    return json({
      error: "bad_json"
    }, 400);
  }
  if (!body.file_id) return json({
    error: "session_not_found"
  }, 404);
  const admin = createClient(Deno.env.get("SUPABASE_URL"), Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"), {
    auth: {
      autoRefreshToken: false,
      persistSession: false
    }
  });
  // مسار المستخدم: الهوية من التوكن، والجلسة لازم تكون بتاعته.
  let uid = null;
  if (!serverMode) {
    const { data: who, error: whoErr } = await admin.auth.getUser(token);
    if (whoErr || !who?.user) return json({
      error: "unauthorized"
    }, 401);
    uid = who.user.id;
  }
  const { data: sess } = await admin.from("upload_sessions").select("id, user_id, path, upload_id, status").eq("id", body.file_id).maybeSingle();
  // السيرفر بيلغي جلسة **موجودة** بس — مفيش إنشاء ولا تخمين.
  if (!sess) return json({
    error: "session_not_found"
  }, 404);
  if (uid !== null && sess.user_id !== uid) return json({
    error: "session_not_found"
  }, 404);
  if (sess.status === "canceled") return json({
    ok: true,
    already: true
  });
  if (sess.status === "completed") {
    // الملف اكتمل خلاص: الإلغاء هنا معناه حذف الملف نفسه، وده مش شغل الدالة دي.
    return json({
      error: "already_completed"
    }, 409);
  }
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
  const res = await aws.fetch(`${endpoint}/${bucket}/${sess.path}?uploadId=${encodeURIComponent(sess.upload_id)}`, {
    method: "DELETE"
  });
  if (!res.ok && res.status !== 404) {
    const text = await res.text();
    console.log(JSON.stringify({
      event: "upload_cancel_b2_error",
      status: res.status,
      body: text.slice(0, 300)
    }));
    return json({
      error: "server_error"
    }, 502);
  }
  await admin.from("upload_sessions").update({
    status: "canceled"
  }).eq("id", sess.id);
  return json({
    ok: true,
    path: sess.path
  });
});