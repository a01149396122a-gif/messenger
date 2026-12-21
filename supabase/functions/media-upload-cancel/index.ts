// media-upload-cancel: إلغاء رفع مجزّأ وسحب الأجزاء من B2.
// من غيرها كل إلغاء بيسيب large file معلّق بياخد مساحة.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { AwsClient } from "https://esm.sh/aws4fetch@1.0.20";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: { ...CORS } });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
  if (!token) return json({ error: "unauthorized" }, 401);

  let body: { file_id?: string };
  try { body = await req.json(); } catch { return json({ error: "bad_json" }, 400); }
  if (!body.file_id) return json({ error: "session_not_found" }, 404);

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: who, error: whoErr } = await admin.auth.getUser(token);
  if (whoErr || !who?.user) return json({ error: "unauthorized" }, 401);

  const { data: sess } = await admin
    .from("upload_sessions")
    .select("id, user_id, path, upload_id, status")
    .eq("id", body.file_id)
    .maybeSingle();

  if (!sess || sess.user_id !== who.user.id) return json({ error: "session_not_found" }, 404);

  if (sess.status === "canceled") return json({ ok: true, already: true });
  if (sess.status === "completed") {
    // الملف اكتمل خلاص: الإلغاء هنا معناه حذف الملف نفسه، وده مش شغل الدالة دي.
    return json({ error: "already_completed" }, 409);
  }

  const endpoint = Deno.env.get("B2_ENDPOINT")!;
  const bucket = Deno.env.get("B2_BUCKET")!;
  const aws = new AwsClient({
    accessKeyId: Deno.env.get("B2_KEY_ID")!,
    secretAccessKey: Deno.env.get("B2_APP_KEY")!,
    service: "s3",
    region: Deno.env.get("B2_REGION")!,
  });

  const res = await aws.fetch(
    `${endpoint}/${bucket}/${sess.path}?uploadId=${encodeURIComponent(sess.upload_id)}`,
    { method: "DELETE" },
  );
  if (!res.ok && res.status !== 404) {
    const text = await res.text();
    console.log(JSON.stringify({ event: "upload_cancel_b2_error", status: res.status, body: text.slice(0, 300) }));
    return json({ error: "server_error" }, 502);
  }

  await admin.from("upload_sessions").update({ status: "canceled" }).eq("id", sess.id);
  return json({ ok: true, path: sess.path });
});
