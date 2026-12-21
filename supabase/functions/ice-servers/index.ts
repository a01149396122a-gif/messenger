// ice-servers: بترجّع STUN + TURN للمكالمات الصوتية/الفيديو.
// إعدادات المزوّد (المضيف + المفتاح + المنطقة) في public.turn_config (RLS مفعّل ومفيش سياسات: service_role بس)، مش في الكود
// ومش في الموبايل. المفتاح بيقعد على السيرفر بس.
// لو المزوّد وقع، بترجع STUN بس عشان المكالمة تحاول اتصال مباشر بدل ما تفشل.

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, GET, OPTIONS",
};

const CACHE_MS = 5 * 60 * 1000;
const TTL_SECONDS = 3600;

type IceServer = { urls: string | string[]; username?: string; credential?: string };

let cache: { at: number; servers: IceServer[]; region: string } | null = null;

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}

const STUN_ONLY: IceServer[] = [
  { urls: ["stun:stun.cloudflare.com:3478", "stun:stun.l.google.com:19302"] },
];

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: { ...CORS } });
  if (req.method !== "POST" && req.method !== "GET") return json({ error: "method_not_allowed" }, 405);

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
  if (!token) return json({ error: "not_signed_in" }, 401);

  const { createClient } = await import("https://esm.sh/@supabase/supabase-js@2");
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const { data: who, error: whoErr } = await admin.auth.getUser(token);
  if (whoErr || !who?.user) return json({ error: "invalid_token" }, 401);

  const { data: allowed } = await admin.rpc("is_allowed", { p_user: who.user.id });
  if (allowed !== true) return json({ error: "invite_required" }, 403);

  const { data: cfg, error: cfgErr } = await admin
    .from("turn_config")
    .select("host, api_key, region")
    .eq("id", 1)
    .maybeSingle();

  if (cfgErr || !cfg?.host || !cfg?.api_key) {
    console.log(JSON.stringify({ event: "ice_servers_no_provider", error: cfgErr?.message ?? null }));
    return json({ ice_servers: STUN_ONLY, ttl_seconds: TTL_SECONDS, region: null, turn: false });
  }

  const region: string = cfg.region ?? "middle_east";

  if (cache && cache.region === region && Date.now() - cache.at < CACHE_MS) {
    return json({ ice_servers: cache.servers, ttl_seconds: TTL_SECONDS, region, turn: true, cached: true });
  }

  try {
    const url = `https://${cfg.host}/api/v1/turn/credentials?apiKey=${encodeURIComponent(cfg.api_key)}&region=${region}`;
    const res = await fetch(url, { headers: { accept: "application/json" } });
    if (!res.ok) {
      console.log(JSON.stringify({ event: "ice_servers_provider_error", status: res.status, body: (await res.text()).slice(0, 300) }));
      return json({ ice_servers: STUN_ONLY, ttl_seconds: 60, region, turn: false });
    }
    const raw = await res.json();
    const list: IceServer[] = (Array.isArray(raw) ? raw : [])
      .map((s: Record<string, unknown>) => {
        const urls = s.urls as string | string[] | undefined;
        if (!urls) return null;
        const out: IceServer = { urls };
        if (typeof s.username === "string" && s.username) out.username = s.username;
        if (typeof s.credential === "string" && s.credential) out.credential = s.credential;
        return out;
      })
      .filter((s): s is IceServer => s !== null);

    if (list.length === 0) {
      return json({ ice_servers: STUN_ONLY, ttl_seconds: 60, region, turn: false });
    }

    cache = { at: Date.now(), servers: list, region };
    return json({ ice_servers: list, ttl_seconds: TTL_SECONDS, region, turn: true });
  } catch (e) {
    console.log(JSON.stringify({ event: "ice_servers_exception", message: String(e).slice(0, 200) }));
    return json({ ice_servers: STUN_ONLY, ttl_seconds: 60, region, turn: false });
  }
});
