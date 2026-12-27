// Edge Function: gif-proxy
//
// بحث وترندينج GIF من Giphy للتطبيق. المفتاح (`GIPHY_API_KEY`) سر على
// السيرفر ومش بيوصل للتطبيق ولا للويب — التطبيق عنده ريبو عام ونسخة ويب
// مفتوحة، فأي مفتاح في العميل معناه إن أي حد يستهلكه.
//
// النشر:
//   supabase secrets set GIPHY_API_KEY=xxxxx
//   supabase functions deploy gif-proxy
//
// الرد: { items: [{ id, title, previewUrl, originalUrl, width, height }],
//         nextOffset } — والشبكة في التطبيق بتحمّل previewUrl (صغيرة) وبتفلتر
// (rating=pg-13) قبل ما أي حاجة توصل.
//
// الكاش: ٦٠ ثانية على نفس الاستعلام — نفس البحث اللي بيتكرر بين أكتر من
// مستخدم مش بيضرب Giphy كل مرة، وحد المعدل بتاعهم محترم.

const CORS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, GET, OPTIONS",
};

const GIPHY = "https://api.giphy.com/v1/gifs";
// المفتاح Beta بحد ١٠٠ طلب/ساعة: الترندينج ٥ دقايق، والبحث ١٠ دقايق
// لكل استعلام. من غير ده التاب بيستهلك الحد في دقايق.
const TTL_TRENDING = 300;
const TTL_SEARCH = 600;
const MAX_CACHE_ENTRIES = 200;
const MAX_LIMIT = 30;

type GifItem = {
  id: string;
  title: string;
  previewUrl: string;
  originalUrl: string;
  width: number;
  height: number;
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

/// `images` في رد Giphy خريطة كبيرة؛ بنقرا منها اللي محتاجينه بس.
function toItem(raw: Record<string, unknown>): GifItem | null {
  const images = raw.images;
  if (!images || typeof images !== "object") return null;
  const map = images as Record<string, Record<string, unknown>>;
  const pick = (...names: string[]) => {
    for (const name of names) {
      const entry = map[name];
      const url = entry?.url;
      if (typeof url === "string" && url.length > 0) return entry!;
    }
    return null;
  };
  // المعاينة صغيرة عن قصد: شبكة من ٢٠+ بلاطة بـoriginal كان بيحمّل مئات
  // الميجابايت على الموبايل.
  const preview = pick("fixed_width_small", "fixed_width", "downsized");
  const original = pick("downsized", "original", "fixed_width");
  if (!preview || !original) return null;
  const id = typeof raw.id === "string" ? raw.id : "";
  if (id.length === 0) return null;
  const num = (value: unknown, fallback: number) => {
    const parsed = typeof value === "string" ? Number(value) : value;
    return typeof parsed === "number" && Number.isFinite(parsed) && parsed > 0
      ? Math.round(parsed)
      : fallback;
  };
  return {
    id,
    title: typeof raw.title === "string" ? raw.title : "",
    previewUrl: String(preview.url),
    originalUrl: String(original.url),
    width: num(original.width, num(preview.width, 200)),
    height: num(original.height, num(preview.height, 150)),
  };
}

const cache = new Map<string, { at: number; body: unknown }>();

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });

  const key = Deno.env.get("GIPHY_API_KEY") ?? "";
  if (key.length === 0) {
    // التطبيق بيعرض ده كـ«السيرفر مش مضبوط» — مش خطأ غامض.
    return json({ error: "missing_key" }, 503);
  }

  const url = new URL(req.url);
  const action = url.searchParams.get("action") === "search" ? "search" : "trending";
  const query = (url.searchParams.get("q") ?? "").trim().slice(0, 80);
  const limitRaw = Number(url.searchParams.get("limit") ?? "20");
  const offsetRaw = Number(url.searchParams.get("offset") ?? "0");
  const limit = Number.isFinite(limitRaw)
    ? Math.min(Math.max(Math.trunc(limitRaw), 1), MAX_LIMIT)
    : 20;
  const offset = Number.isFinite(offsetRaw)
    ? Math.max(Math.trunc(offsetRaw), 0)
    : 0;

  // «بحث» بكلمة فاضية = ترندينج، زي واتساب.
  const search = action === "search" && query.length > 0;
  const cacheKey = `${search ? `q:${query}` : "trending"}|${limit}|${offset}`;
  const ttl = search ? TTL_SEARCH : TTL_TRENDING;
  const hit = cache.get(cacheKey);
  if (hit && Date.now() - hit.at < ttl * 1000) {
    return json(hit.body);
  }

  const endpoint = search
    ? `${GIPHY}/search?api_key=${key}&q=${encodeURIComponent(query)}` +
      `&limit=${limit}&offset=${offset}&rating=pg-13&lang=ar`
    : `${GIPHY}/trending?api_key=${key}&limit=${limit}&offset=${offset}` +
      `&rating=pg-13`;

  let upstream: Response;
  try {
    upstream = await fetch(endpoint, {
      signal: AbortSignal.timeout(8000),
    });
  } catch (_) {
    return json({ error: "upstream_unreachable" }, 504);
  }
  if (!upstream.ok) {
    // مفتاح مرفوض أو حد معدل: بنقول للتطبيق الحالة بدل ما نرجّع شبكة فاضية.
    return json({ error: "upstream_error", status: upstream.status }, 502);
  }

  let payload: Record<string, unknown>;
  try {
    payload = (await upstream.json()) as Record<string, unknown>;
  } catch (_) {
    return json({ error: "bad_upstream_json" }, 502);
  }

  const raw = Array.isArray(payload.data) ? payload.data : [];
  const items: GifItem[] = [];
  for (const entry of raw) {
    if (!entry || typeof entry !== "object") continue;
    const item = toItem(entry as Record<string, unknown>);
    if (item) items.push(item);
  }

  // العميل بيحسب hasMore كـ (offset + limit < nextOffset)، يعني بيعامل
  // nextOffset كإجمالي مش كإزاحة تالية. لو رجّعنا offset+items.length
  // الترقيم بيقف بعد أول صفحة. فبنرجّع total_count بتاع Giphy.
  const pagination = payload.pagination;
  const totalCount =
    pagination && typeof pagination === "object" &&
    typeof (pagination as Record<string, unknown>).total_count === "number"
      ? ((pagination as Record<string, unknown>).total_count as number)
      : offset + items.length;

  const body = { items, nextOffset: totalCount };
  if (cache.size >= MAX_CACHE_ENTRIES) {
    const oldest = cache.keys().next().value;
    if (oldest !== undefined) cache.delete(oldest);
  }
  cache.set(cacheKey, { at: Date.now(), body });
  return json(body);
});
