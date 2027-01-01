// delete-account: an account removes itself and nothing else.
// Identity comes only from the caller's own JWT; there is no id parameter, so a caller
// cannot delete anybody but themselves. Idempotent: a second call on an account that is
// already gone returns the same success shape. Rate limited to 3 calls per hour per user.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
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
Deno.serve(async (req)=>{
  if (req.method === "OPTIONS") return new Response("ok", {
    headers: CORS
  });
  if (req.method !== "POST") return json({
    error: "method_not_allowed"
  }, 405);
  const authHeader = req.headers.get("Authorization") ?? "";
  const token = authHeader.startsWith("Bearer ") ? authHeader.slice(7) : "";
  if (!token) return json({
    error: "not_signed_in"
  }, 401);
  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const admin = createClient(url, serviceKey, {
    auth: {
      autoRefreshToken: false,
      persistSession: false
    }
  });
  // Who is calling. Taken from their token, never from the request body.
  const { data: who, error: whoErr } = await admin.auth.getUser(token);
  const user = who?.user;
  if (whoErr || !user) return json({
    error: "not_signed_in"
  }, 401);
  const uid = user.id;
  // 3 attempts per hour per user.
  const { data: rateOk, error: rateErr } = await admin.rpc("account_delete_rate", {
    p_user: uid
  });
  if (rateErr) return json({
    error: "rate_check_failed",
    detail: rateErr.message
  }, 500);
  if (rateOk !== true) return json({
    error: "too_many_requests"
  }, 429);
  // Sticker files are personal and have no message behind them, so they go with the account.
  // Media attached to messages is kept: the message row stays readable for everyone else,
  // and a file removed under it would leave a broken attachment.
  try {
    const { data: files } = await admin.storage.from("stickers").list(uid, {
      limit: 1000
    });
    const paths = (files ?? []).filter((f)=>f.id).map((f)=>`${uid}/${f.name}`);
    if (paths.length) await admin.storage.from("stickers").remove(paths);
  } catch (_) {
  // Storage cleanup must never block the deletion itself.
  }
  const { error: delErr } = await admin.auth.admin.deleteUser(uid);
  if (delErr) {
    // Already gone counts as success: the call is idempotent.
    if (/not\s*found/i.test(delErr.message)) return json({
      deleted: true,
      already: true
    });
    return json({
      error: "delete_failed",
      detail: delErr.message
    }, 500);
  }
  return json({
    deleted: true
  });
});