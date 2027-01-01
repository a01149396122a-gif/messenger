// media-upload-finish: إقفال الرفع المجزّأ.
// قاعدة صارمة: ما بترجعش ok قبل ما تتأكد من الحجم النهائي بـHEAD على B2.
// الـETags بتتجاب من B2 نفسه (ListParts) مش من العميل — عشان محدش يزوّر جزء.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};
const MB = 1024 * 1024;
const MIN_PART = 5 * MB;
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
  if (sess.status === "completed") return json({
    ok: true,
    path: sess.path,
    size: sess.size_bytes,
    already: true
  });
  if (new Date(sess.expires_at).getTime() < Date.now()) return json({
    error: "session_expired"
  }, 410);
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
  const target = `${endpoint}/${bucket}/${sess.path}`;
  // 1) الأجزاء الحقيقية من B2
  const listRes = await aws.fetch(`${target}?uploadId=${encodeURIComponent(sess.upload_id)}`, {
    method: "GET"
  });
  const listXml = await listRes.text();
  if (!listRes.ok) {
    if (listRes.status === 404) return json({
      error: "session_not_found"
    }, 404);
    console.log(JSON.stringify({
      event: "upload_finish_list_error",
      status: listRes.status,
      body: listXml.slice(0, 300)
    }));
    return json({
      error: "server_error"
    }, 502);
  }
  const found = [];
  const partRe = /<Part>([\s\S]*?)<\/Part>/g;
  let m;
  while((m = partRe.exec(listXml)) !== null){
    const chunk = m[1];
    const num = Number((chunk.match(/<PartNumber>(\d+)<\/PartNumber>/) ?? [])[1]);
    const size = Number((chunk.match(/<Size>(\d+)<\/Size>/) ?? [])[1]);
    const etag = (chunk.match(/<ETag>([\s\S]*?)<\/ETag>/) ?? [])[1] ?? "";
    if (Number.isFinite(num) && etag) found.push({
      number: num,
      size: Number.isFinite(size) ? size : 0,
      etag: etag.trim()
    });
  }
  found.sort((a, b)=>a.number - b.number);
  // 2) تحقق: كل الأجزاء موجودة، والأحجام مطابقة (5 ميجا لكل جزء غير الأخير)
  const missing = [];
  for(let n = 1; n <= sess.part_count; n++)if (!found.some((p)=>p.number === n)) missing.push(n);
  if (missing.length > 0) {
    return json({
      error: "size_mismatch",
      reason: "missing_parts",
      missing,
      parts_received: found.map((p)=>p.number)
    }, 409);
  }
  const total = found.reduce((sum, p)=>sum + p.size, 0);
  if (total !== sess.size_bytes) {
    return json({
      error: "size_mismatch",
      got: total,
      expected: sess.size_bytes
    }, 409);
  }
  const badPart = found.find((p)=>p.number !== sess.part_count && p.size < MIN_PART);
  if (badPart) {
    return json({
      error: "size_mismatch",
      reason: "part_too_small",
      part: badPart.number,
      size: badPart.size,
      min: MIN_PART
    }, 409);
  }
  // 3) الإقفال
  const xml = "<CompleteMultipartUpload>" + found.map((p)=>`<Part><PartNumber>${p.number}</PartNumber><ETag>${p.etag}</ETag></Part>`).join("") + "</CompleteMultipartUpload>";
  const doneRes = await aws.fetch(`${target}?uploadId=${encodeURIComponent(sess.upload_id)}`, {
    method: "POST",
    body: xml,
    headers: {
      "content-type": "application/xml"
    }
  });
  const doneXml = await doneRes.text();
  if (!doneRes.ok) {
    console.log(JSON.stringify({
      event: "upload_finish_complete_error",
      status: doneRes.status,
      body: doneXml.slice(0, 400)
    }));
    return json({
      error: "server_error"
    }, 502);
  }
  // 4) تأكيد الحجم النهائي على B2 قبل أي ok
  const headRes = await aws.fetch(target, {
    method: "HEAD"
  });
  const headSize = Number(headRes.headers.get("content-length") ?? "-1");
  if (!headRes.ok || headSize !== sess.size_bytes) {
    console.log(JSON.stringify({
      event: "upload_finish_size_mismatch",
      head_status: headRes.status,
      head_size: headSize,
      expected: sess.size_bytes
    }));
    return json({
      error: "size_mismatch",
      got: headSize,
      expected: sess.size_bytes
    }, 409);
  }
  await admin.from("upload_sessions").update({
    status: "completed",
    completed_at: new Date().toISOString()
  }).eq("id", sess.id);
  return json({
    ok: true,
    path: sess.path,
    size: headSize,
    content_type: null
  });
});