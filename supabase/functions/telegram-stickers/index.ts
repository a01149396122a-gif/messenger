// Edge Function: telegram-stickers
//
// استيراد حزمة ملصقات تيليجرام باللينك.
//
// ليه محتاج سيرفر: Bot API مش بيرد غير بتوكن، والتوكن ده سر واحد لكل
// التطبيق. لو حطّيناه في العميل، أي حد يفكّ الـAPK ياخده ويشغّل البوت
// باسمنا. فالتوكن عايش هنا بس:
//
//   supabase secrets set TELEGRAM_BOT_TOKEN=123456:AA...
//   supabase functions deploy telegram-stickers
//
// الرد على POST { setName }:
//   { title, publisher, isAnimated, stickers: [{ url, emoji }] }
// وكل `url` بيرجع لنفس الدالة بـ`?file=<file_id>` — يعني البايتات بتعدّي
// من هنا، والتوكن مش بيوصل للتطبيق أبدًا.
//
// الأخطاء: { error: 'bad_request' | 'not_configured' | 'pack_not_found'
//                | 'animated_pack' | 'rate_limited' | 'upstream' }

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, GET, OPTIONS",
};

const API = "https://api.telegram.org";
// ميتاداتا الحزمة بتتغير نادرًا؛ الملفات نفسها بتفضل صالحة ساعة على الأقل.
const TTL_PACK = 600;
const TTL_FILE = 3600;
const MAX_CACHE_ENTRIES = 300;
const MAX_STICKERS = 120;
const MAX_STICKER_BYTES = 1024 * 1024;
// حد بسيط لكل IP: الاستيراد مش عملية متكررة، وأي رقم أكبر من كده
// معناه حد بيستغل الدالة كـCDN.
const RATE_LIMIT = 30;
const RATE_WINDOW_MS = 60_000;

const NAME_PATTERN = /^[A-Za-z0-9_]{1,64}$/;

type PackEntry = {
  title: string;
  publisher: string;
  isAnimated: boolean;
  stickers: { id: string; emoji: string }[];
  at: number;
};

const packCache = new Map<string, PackEntry>();
const fileCache = new Map<string, { path: string; at: number }>();
const hits = new Map<string, { count: number; resetAt: number }>();

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

function token(): string | null {
  const value = Deno.env.get("TELEGRAM_BOT_TOKEN");
  return value && value.trim().length > 0 ? value.trim() : null;
}

/// حد المعدل في الذاكرة: كل isolate عنده عدّاده، وده كفاية لحماية
/// التوكن من سحب جماعي مش لحماية دقيقة موزّعة.
function rateLimited(ip: string): boolean {
  const now = Date.now();
  const entry = hits.get(ip);
  if (!entry || now > entry.resetAt) {
    hits.set(ip, { count: 1, resetAt: now + RATE_WINDOW_MS });
    if (hits.size > 5000) {
      for (const [key, value] of hits) {
        if (now > value.resetAt) hits.delete(key);
      }
    }
    return false;
  }
  entry.count += 1;
  return entry.count > RATE_LIMIT;
}

function trimCaches(): void {
  if (packCache.size > MAX_CACHE_ENTRIES) packCache.clear();
  if (fileCache.size > MAX_CACHE_ENTRIES * 4) fileCache.clear();
}

async function telegram(method: string, params: Record<string, string>): Promise<Response> {
  const key = token();
  if (!key) throw new Error("not_configured");
  const query = new URLSearchParams(params).toString();
  return await fetch(`${API}/bot${key}/${method}?${query}`, {
    signal: AbortSignal.timeout(15_000),
  });
}

async function loadPack(setName: string, selfUrl: string): Promise<PackEntry | Response> {
  const cached = packCache.get(setName);
  if (cached && Date.now() - cached.at < TTL_PACK * 1000) return cached;

  const response = await telegram("getStickerSet", { name: setName });
  if (!response.ok) {
    // 400 من تيليجرام = الحزمة مش موجودة أو الاسم غلط.
    if (response.status === 400) return json({ error: "pack_not_found" }, 404);
    return json({ error: "upstream" }, 502);
  }
  const body = await response.json();
  const result = body?.result;
  if (!result || !Array.isArray(result.stickers)) {
    return json({ error: "pack_not_found" }, 404);
  }
  // المتحرك (.tgs) والفيديو (.webm) مش متوافقين مع واتساب؛ بنقولها
  // صريحة بدل ما نستورد حزمة ناقصة.
  if (result.is_animated === true || result.is_video === true || result.sticker_type === "mask") {
    return json({ error: "animated_pack" }, 415);
  }

  const stickers: { id: string; emoji: string }[] = [];
  for (const sticker of result.stickers) {
    if (stickers.length >= MAX_STICKERS) break;
    if (sticker?.is_animated === true || sticker?.is_video === true) continue;
    const id = typeof sticker?.file_id === "string" ? sticker.file_id : "";
    if (!id) continue;
    stickers.push({ id, emoji: typeof sticker?.emoji === "string" ? sticker.emoji : "" });
  }
  if (stickers.length === 0) return json({ error: "animated_pack" }, 415);

  const entry: PackEntry = {
    title: typeof result.title === "string" ? result.title : setName,
    publisher: "تيليجرام",
    isAnimated: false,
    stickers,
    at: Date.now(),
  };
  packCache.set(setName, entry);
  trimCaches();
  void selfUrl;
  return entry;
}

async function proxyFile(fileId: string): Promise<Response> {
  let path = "";
  const cached = fileCache.get(fileId);
  if (cached && Date.now() - cached.at < TTL_FILE * 1000) {
    path = cached.path;
  } else {
    const metaResponse = await telegram("getFile", { file_id: fileId });
    if (!metaResponse.ok) return json({ error: "upstream" }, 502);
    const meta = await metaResponse.json();
    path = typeof meta?.result?.file_path === "string" ? meta.result.file_path : "";
    if (!path) return json({ error: "upstream" }, 502);
    fileCache.set(fileId, { path, at: Date.now() });
    trimCaches();
  }

  const key = token();
  if (!key) return json({ error: "not_configured" }, 503);
  const fileResponse = await fetch(`${API}/file/bot${key}/${path}`, {
    signal: AbortSignal.timeout(20_000),
  });
  if (!fileResponse.ok) {
    // المسار انتهت صلاحيته: نشيله من الكاش والطلب الجاي هيجيبه من جديد.
    fileCache.delete(fileId);
    return json({ error: "upstream" }, 502);
  }
  const length = Number(fileResponse.headers.get("content-length") ?? "0");
  if (length > MAX_STICKER_BYTES) return json({ error: "upstream" }, 502);
  const bytes = new Uint8Array(await fileResponse.arrayBuffer());
  if (bytes.byteLength === 0 || bytes.byteLength > MAX_STICKER_BYTES) {
    return json({ error: "upstream" }, 502);
  }
  return new Response(bytes, {
    status: 200,
    headers: {
      ...CORS,
      "Content-Type": "image/webp",
      "Cache-Control": "public, max-age=3600",
    },
  });
}

Deno.serve(async (request: Request): Promise<Response> => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (!token()) return json({ error: "not_configured" }, 503);

  const ip = request.headers.get("x-forwarded-for")?.split(",")[0]?.trim() || "unknown";
  if (rateLimited(ip)) return json({ error: "rate_limited" }, 429);

  const url = new URL(request.url);
  try {
    if (request.method === "GET") {
      const fileId = url.searchParams.get("file")?.trim() ?? "";
      if (!fileId) return json({ error: "bad_request" }, 400);
      return await proxyFile(fileId);
    }
    if (request.method !== "POST") return json({ error: "bad_request" }, 405);

    let body: unknown = null;
    try {
      body = await request.json();
    } catch {
      return json({ error: "bad_request" }, 400);
    }
    const setName = typeof (body as { setName?: unknown })?.setName === "string"
      ? ((body as { setName: string }).setName).trim()
      : "";
    if (!NAME_PATTERN.test(setName)) return json({ error: "bad_request" }, 400);

    const pack = await loadPack(setName, url.origin);
    if (pack instanceof Response) return pack;

    const base = `${url.origin}${url.pathname}`;
    return json({
      title: pack.title,
      publisher: pack.publisher,
      isAnimated: pack.isAnimated,
      stickers: pack.stickers.map((sticker) => ({
        url: `${base}?file=${encodeURIComponent(sticker.id)}`,
        emoji: sticker.emoji,
      })),
    });
  } catch (error) {
    if (error instanceof Error && error.message === "not_configured") {
      return json({ error: "not_configured" }, 503);
    }
    return json({ error: "upstream" }, 502);
  }
});
