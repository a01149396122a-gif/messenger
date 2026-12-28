// media-upload-status: أي أجزاء وصلت فعلاً في جلسة رفع مجزّأ.
// العميل بيناديها بعد ما التطبيق يتقفل أو النت يرجع، ويبعت الناقص بس.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};
function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS,
      "Content-Type": "application/json"
    }
  });
}
// قراءة أسرار B2 بنفس ترتيب media-upload-url: `_1` الأول وبعدين الاسم القديم.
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
  if (!body.file_id) return json({
    error: "session_not_found"
  }, 404);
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
  const { data: sess } = await admin.from("upload_sessions").select("id, user_id, path, size_bytes, part_size, part_count, upload_id, status, expires_at").eq("id", body.file_id).maybeSingle();
  if (!sess || sess.user_id !== who.user.id) return json({
    error: "session_not_found"
  }, 404);
  if (sess.status === "canceled") return json({
    error: "session_not_found"
  }, 404);
  if (new Date(sess.expires_at).getTime() < Date.now()) return json({
    error: "session_expired"
  }, 410);
  if (sess.status === "completed") {
    return json({
      ok: true,
      completed: true,
      size: sess.size_bytes,
      part_size: sess.part_size,
      parts_received: []
    });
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
  const listRes = await aws.fetch(`${endpoint}/${bucket}/${sess.path}?uploadId=${encodeURIComponent(sess.upload_id)}`, {
    method: "GET"
  });
  const listXml = await listRes.text();
  if (!listRes.ok) {
    if (listRes.status === 404) return json({
      error: "session_not_found"
    }, 404);
    console.log(JSON.stringify({
      event: "upload_status_b2_error",
      status: listRes.status,
      body: listXml.slice(0, 300)
    }));
    return json({
      error: "server_error"
    }, 502);
  }
  const received = [];
  const partRe = /<Part>([\s\S]*?)<\/Part>/g;
  let m;
  while((m = partRe.exec(listXml)) !== null){
    const chunk = m[1];
    const num = Number((chunk.match(/<PartNumber>(\d+)<\/PartNumber>/) ?? [])[1]);
    const size = Number((chunk.match(/<Size>(\d+)<\/Size>/) ?? [])[1]);
    if (Number.isFinite(num)) received.push({
      number: num,
      size: Number.isFinite(size) ? size : 0
    });
  }
  received.sort((a, b)=>a.number - b.number);
  return json({
    ok: true,
    completed: false,
    size: sess.size_bytes,
    part_size: sess.part_size,
    part_count: sess.part_count,
    parts_received: received.map((p)=>p.number),
    parts: received,
    expires_at: sess.expires_at
  });
});