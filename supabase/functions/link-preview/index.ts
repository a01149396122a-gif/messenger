// Edge Function: link-preview
//
// بتاخد لينك من التطبيق وبترجّع معاينة: عنوان، وصف، صورة، اسم الموقع.
// الكاش في جدول link_previews لمدة 7 أيام — نفس اللينك مش بيتجاب من النت
// تاني غير بعد الأسبوع.
//
// النشر:
//   supabase functions deploy link-preview
// (محتاجة SUPABASE_URL و SUPABASE_ANON_KEY و SUPABASE_SERVICE_ROLE_KEY —
//  الثلاثة موجودين في الدوال تلقائيًا.)
//
// الحماية من SSRF إجبارية ومش قابلة للتعطيل:
//   - http/https بس، ومن غير يوزر/باسورد في اللينك
//   - بنرفض العناوين الخاصة (127/8, 10/8, 172.16/12, 192.168/16, 169.254/16,
//     ::1, fc00::/7 …) سواء كانت مكتوبة كـ IP أو طلعت من DNS
//   - إعادة التوجيه بتتتبع بإيدينا (max 3)، وكل قفزة بتتحقق من جديد
//   - مدة الطلب 5 ثواني، وأقصى حجم للصفحة 512 كيلوبايت
//
// مفيش مكتبة سكرابينج هنا: تحليل الـ meta tags في link_preview.ts، عشان
// الدالة ما تقعش لو مكتبة بعيدة اتغيّرت.

import { createClient } from "npm:@supabase/supabase-js@2";
import { normalizeUrl, parsePreview, sha256Hex } from "./link_preview.ts";
import { fetchGuarded } from "./fetch_guarded.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
// المفتاح السري الجديد: مشروع Supabase بيستخدم sb_secret بدل service_role.
// بنقرا الاتنين عشان الدالة تشتغل في الاتجاهين، والأولوية للجديد.
const SECRET_KEY = Deno.env.get("SUPABASE_SECRET_KEY") ??
  Deno.env.get("SB_SECRET_KEY") ??
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
  "";
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";


/// لينكات فيها توكن دعوة أو إعادة تعيين — ممنوع معاينة أو كاش.
function isSensitiveUrl(url: string): boolean {
  const lowered = url.toLowerCase();
  if (lowered.includes("type=recovery") || lowered.includes("type=invite")) {
    return true;
  }
  if (lowered.includes("token=") || lowered.includes("token_hash=")) return true;
  if (lowered.includes("/auth/v1/verify")) return true;
  return false;
}

/// صلاحية الكاش — نفس الرقم في التطبيق.
const CACHE_DAYS = 7;

const CORS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

/// شكل الرد اللي التطبيق فاهمه: preview أو null.
function empty(): Response {
  return json({ preview: null });
}

// ================= الدالة =================

Deno.serve(async (request: Request): Promise<Response> => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: CORS });
  }
  if (request.method !== "POST") {
    return json({ error: "method_not_allowed" }, 405);
  }

  // مستخدم مسجل بس — الدالة مش مفتوحة للعالم.
  const authHeader = request.headers.get("Authorization") ?? "";
  if (!authHeader.toLowerCase().startsWith("bearer ")) {
    return json({ error: "unauthorized" }, 401);
  }
  if (SUPABASE_URL === "" || ANON_KEY === "") {
    return json({ error: "not_configured" }, 503);
  }

  const userClient = createClient(SUPABASE_URL, ANON_KEY, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: userError } = await userClient.auth.getUser();
  if (userError !== null || !userData?.user) {
    return json({ error: "unauthorized" }, 401);
  }

  let payload: { url?: unknown };
  try {
    payload = await request.json();
  } catch {
    return json({ error: "bad_request" }, 400);
  }
  const raw = typeof payload?.url === "string" ? payload.url : "";
  const normalized = normalizeUrl(raw);
  if (normalized === null) return json({ error: "invalid_url" }, 400);

  // لينكات الدعوة/إعادة تعيين كلمة السر مش بتتعاين: معاينتها معناها إن
  // التوكن بيتقرا ويتخزن، وكارت دعوة في الشات مش فايدة أصلًا.
  if (isSensitiveUrl(normalized)) return json({ error: "not_previewable" }, 400);

  const admin = SECRET_KEY === ""
    ? null
    : createClient(SUPABASE_URL, SECRET_KEY, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
  const db = admin ?? userClient;
  const urlHash = await sha256Hex(normalized);

  // ١) الكاش
  try {
    const { data: cached } = await db
      .from("link_previews")
      .select("url, title, description, image, site_name, fetched_at")
      .eq("url_hash", urlHash)
      .maybeSingle();
    if (cached) {
      const fetchedAt = Date.parse(String(cached.fetched_at ?? ""));
      const fresh = Number.isFinite(fetchedAt) &&
        Date.now() - fetchedAt < CACHE_DAYS * 24 * 60 * 60 * 1000;
      if (fresh) {
        return json({
          preview: {
            url: cached.url,
            title: cached.title,
            description: cached.description,
            image: cached.image,
            site_name: cached.site_name,
          },
          cached: true,
        });
      }
    }
  } catch {
    // الكاش مش موجود أو الجدول لسه ما اتعملش — بنكمل عادي.
  }

  // ٢) الجلب من النت
  const fetched = await fetchGuarded(normalized);
  if (fetched === null) return empty();

  const preview = parsePreview(fetched.html, fetched.finalUrl);
  if (preview.title === null && preview.description === null && preview.image === null) {
    return empty();
  }

  // ٣) الحفظ في الكاش
  try {
    await db.from("link_previews").upsert({
      url_hash: urlHash,
      url: preview.url,
      title: preview.title,
      description: preview.description,
      image: preview.image,
      site_name: preview.site_name,
      fetched_at: new Date().toISOString(),
    }, { onConflict: "url_hash" });
  } catch {
    // فشل الحفظ مش سبب نفشّل المعاينة.
  }

  return json({ preview });
});
