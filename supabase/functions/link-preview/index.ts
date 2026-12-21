// link-preview — single-file build for the dashboard editor.
// Merged from main: supabase/functions/link-preview/{link_preview.ts, fetch_guarded.ts, index.ts}.
// Only relative imports were removed and one duplicate constant dropped; no logic changed.

// الأجزاء النقية من دالة link-preview: تنضيف اللينك، فحص العناوين
// الخاصة، وتحليل الـ Open Graph. مفيش شبكة هنا خالص — عشان تتختبر لوحدها.

const MAX_URL_LENGTH = 2048;
const MAX_TITLE = 300;
const MAX_DESCRIPTION = 500;

/// تنضيف اللينك: من غير fragment ولا سلاش زيادة، والهوست بحروف صغيرة.
/// نفس الشكل ده هو اللي بيتحسب عليه الـ hash في التطبيق.
export function normalizeUrl(raw: string): string | null {
  const value = (raw ?? "").trim();
  if (value.length === 0 || value.length > MAX_URL_LENGTH) return null;
  let parsed: URL;
  try {
    parsed = new URL(value);
  } catch {
    return null;
  }
  if (parsed.protocol !== "http:" && parsed.protocol !== "https:") return null;
  if (parsed.username !== "" || parsed.password !== "") return null;
  parsed.hash = "";
  if (parsed.pathname.length > 1 && parsed.pathname.endsWith("/")) {
    parsed.pathname = parsed.pathname.slice(0, -1);
  }
  return parsed.toString();
}

export async function sha256Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

// ================= فحص العناوين (SSRF) =================

export const BLOCKED_HOSTNAMES = new Set([
  "localhost",
  "localhost.localdomain",
  "ip6-localhost",
  "ip6-loopback",
  "metadata",
  "metadata.google.internal",
  "instance-data",
]);

export function parseIpv4(value: string): number[] | null {
  const parts = value.split(".");
  if (parts.length !== 4) return null;
  const out: number[] = [];
  for (const part of parts) {
    if (!/^\d{1,3}$/.test(part)) return null;
    const n = Number(part);
    if (n > 255) return null;
    out.push(n);
  }
  return out;
}

/// كل النطاقات اللي ممنوعة في IPv4: الخاصة والمحجوزة والـ loopback والـ link-local.
export function ipv4IsBlocked(octets: number[]): boolean {
  const [a, b] = octets;
  if (a === 0) return true; // 0.0.0.0/8
  if (a === 10) return true; // 10/8
  if (a === 127) return true; // 127/8
  if (a === 169 && b === 254) return true; // 169.254/16
  if (a === 172 && b >= 16 && b <= 31) return true; // 172.16/12
  if (a === 192 && b === 168) return true; // 192.168/16
  if (a === 192 && b === 0) return true; // 192.0.0/24 و 192.0.2/24
  if (a === 100 && b >= 64 && b <= 127) return true; // 100.64/10 (CGNAT)
  if (a === 198 && (b === 18 || b === 19)) return true; // 198.18/15
  if (a === 198 && b === 51) return true; // 198.51.100/24
  if (a === 203 && b === 0) return true; // 203.0.113/24
  if (a >= 224) return true; // multicast + reserved + broadcast
  return false;
}

export function ipv6IsBlocked(address: string): boolean {
  const value = address.toLowerCase().split("%")[0];
  if (value === "::" || value === "::1") return true;
  // ::ffff:192.168.1.1 — IPv4 مدسوس جوه IPv6
  const mapped = value.match(/^::ffff:(\d{1,3}(?:\.\d{1,3}){3})$/);
  if (mapped) {
    const v4 = parseIpv4(mapped[1]);
    return v4 === null ? true : ipv4IsBlocked(v4);
  }
  const head = value.split(":")[0];
  const first = head === "" ? 0 : parseInt(head, 16);
  if (Number.isNaN(first)) return true;
  if ((first & 0xfe00) === 0xfc00) return true; // fc00::/7 (unique local)
  if ((first & 0xffc0) === 0xfe80) return true; // fe80::/10 (link-local)
  if ((first & 0xff00) === 0xff00) return true; // ff00::/8 (multicast)
  if ((first & 0xfe00) === 0x0200) return true; // 2001:db8::/32 documentation يبدأ 0x2001
  return false;
}

/// فحص الاسم نفسه من غير DNS: أسماء معروفة بأنها داخلية.
export function hostnameIsBlocked(host: string): boolean {
  const value = host.toLowerCase().replace(/\.$/, "");
  if (value === "") return true;
  if (BLOCKED_HOSTNAMES.has(value)) return true;
  const suffixes = [".localhost", ".local", ".internal", ".home.arpa", ".lan", ".corp"];
  return suffixes.some((suffix) => value.endsWith(suffix));
}

// ================= تحليل الـ Open Graph =================

const ENTITIES: Record<string, string> = {
  amp: "&",
  lt: "<",
  gt: ">",
  quot: '"',
  apos: "'",
  nbsp: " ",
  "#39": "'",
  "#x27": "'",
  "#x2f": "/",
};

export function decodeEntities(text: string): string {
  return text.replace(/&(#x?[0-9a-fA-F]+|[a-zA-Z]+);/g, (whole: string, name: string) => {
    const key = name.toLowerCase();
    const known = ENTITIES[key];
    if (known !== undefined) return known;
    if (key.startsWith("#x") || key.startsWith("#")) {
      const code = key.startsWith("#x") ? parseInt(key.slice(2), 16) : parseInt(key.slice(1), 10);
      if (Number.isFinite(code) && code > 0 && code <= 0x10ffff) {
        try {
          return String.fromCodePoint(code);
        } catch {
          return whole;
        }
      }
    }
    return whole;
  });
}

export function cleanText(value: string | null | undefined, max: number): string | null {
  if (!value) return null;
  const text = decodeEntities(value).replace(/\s+/g, " ").trim();
  if (text.length === 0) return null;
  return text.length > max ? text.slice(0, max).trim() : text;
}

/// meta tags → خريطة (property/name → content). أول قيمة بتفوز.
export function metaTags(html: string): Map<string, string> {
  const head = html.slice(0, 400_000);
  const tags = new Map<string, string>();
  const metaPattern = /<meta\b[^>]*>/gi;
  const attrPattern = /([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*=\s*("([^"]*)"|'([^']*)'|([^\s"'>]+))/g;
  for (const match of head.matchAll(metaPattern)) {
    const attrs = new Map<string, string>();
    for (const attr of match[0].matchAll(attrPattern)) {
      const name = attr[1].toLowerCase();
      const value = attr[3] ?? attr[4] ?? attr[5] ?? "";
      if (!attrs.has(name)) attrs.set(name, value);
    }
    const key = (attrs.get("property") ?? attrs.get("name") ?? "").trim().toLowerCase();
    const content = attrs.get("content");
    if (key === "" || content === undefined) continue;
    if (!tags.has(key)) tags.set(key, content);
  }
  return tags;
}

export function titleTag(html: string): string | null {
  const match = html.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
  return match ? match[1] : null;
}

export function absoluteImage(raw: string | undefined, base: string): string | null {
  if (!raw) return null;
  try {
    const resolved = new URL(decodeEntities(raw).trim(), base);
    if (resolved.protocol !== "http:" && resolved.protocol !== "https:") return null;
    return resolved.toString();
  } catch {
    return null;
  }
}

export interface Preview {
  url: string;
  title: string | null;
  description: string | null;
  image: string | null;
  site_name: string | null;
}

export function parsePreview(html: string, finalUrl: string): Preview {
  const tags = metaTags(html);
  const title = cleanText(
    tags.get("og:title") ?? tags.get("twitter:title") ?? titleTag(html) ?? null,
    MAX_TITLE,
  );
  const description = cleanText(
    tags.get("og:description") ?? tags.get("twitter:description") ?? tags.get("description") ??
      null,
    MAX_DESCRIPTION,
  );
  const image = absoluteImage(
    tags.get("og:image") ?? tags.get("og:image:url") ?? tags.get("twitter:image"),
    finalUrl,
  );
  let siteName = cleanText(tags.get("og:site_name"), MAX_TITLE);
  if (siteName === null) {
    try {
      siteName = new URL(finalUrl).hostname.replace(/^www\./, "");
    } catch {
      siteName = null;
    }
  }
  return { url: finalUrl, title, description, image, site_name: siteName };
}

// الجلب المحمي للدالة link-preview: فحص العنوان (SSRF)، متابعة إعادة
// التوجيه بإيدينا، مهل 5 ثواني، وحد للحجم.


/// مهلة السلسلة كلها (5 ثواني).
export const TIMEOUT_MS = 5000;
/// أقصى حجم بنقراه من الصفحة.
export const MAX_BYTES = 512 * 1024;
/// أقصى عدد إعادة توجيه.
export const MAX_REDIRECTS = 3;
// (dropped duplicate declaration of MAX_URL_LENGTH from the merge)

export interface FetchResult {
  finalUrl: string;
  html: string;
}

/// بيرجّع سبب الرفض، أو null لو العنوان مسموح.
export async function blockedReason(url: URL): Promise<string | null> {
  const host = url.hostname.toLowerCase().replace(/\.$/, "");
  if (hostnameIsBlocked(host)) return "blocked hostname";

  // مكتوب كـ IP أصلاً؟
  const bare = host.startsWith("[") ? host.slice(1, -1) : host;
  const v4 = parseIpv4(bare);
  if (v4 !== null) return ipv4IsBlocked(v4) ? "private address" : null;
  if (bare.includes(":")) return ipv6IsBlocked(bare) ? "private address" : null;

  // اسم موقع: بنحلّه ونفحص كل العناوين اللي بيرجعها.
  const addresses = await resolveHost(bare);
  if (addresses === null || addresses.length === 0) return "cannot resolve host";
  for (const address of addresses) {
    const parsedV4 = parseIpv4(address);
    if (parsedV4 !== null) {
      if (ipv4IsBlocked(parsedV4)) return "private address";
      continue;
    }
    if (ipv6IsBlocked(address)) return "private address";
  }
  return null;
}

/// كل عناوين الاسم (A + AAAA). null يعني فشل التحقق — وبنرفض في الحالة دي.
async function resolveHost(host: string): Promise<string[] | null> {
  const out: string[] = [];
  let unsupported = false;
  for (const type of ["A", "AAAA"] as const) {
    try {
      const records = await Deno.resolveDns(host, type);
      out.push(...records);
    } catch (error) {
      const message = String(error);
      // نوع مش موجود (مفيش AAAA مثلاً) — عادي، مش فشل.
      if (/no (records|data)|not found|NXDOMAIN|empty/i.test(message)) continue;
      // الرنتايم مش بيدعم حل الأسماء: بنكمل بفحص الأسماء المعروفة بس.
      if (/not supported|not implemented|permission/i.test(message)) {
        unsupported = true;
        continue;
      }
      return null;
    }
  }
  if (unsupported && out.length === 0) return [];
  return out;
}

/// طلب محمي: مهل 5 ثواني، متابعة إعادة التوجيه بإيدينا، وحد للحجم.
export async function fetchGuarded(start: string): Promise<FetchResult | null> {
  const deadline = Date.now() + TIMEOUT_MS;
  let current = start;

  for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
    let target: URL;
    try {
      target = new URL(current);
    } catch {
      return null;
    }
    if (await blockedReason(target) !== null) return null;

    const remaining = deadline - Date.now();
    if (remaining <= 0) return null;

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), remaining);
    let response: Response;
    try {
      response = await fetch(target.toString(), {
        redirect: "manual",
        signal: controller.signal,
        headers: {
          "User-Agent": "Mozilla/5.0 (compatible; MessengerLinkPreview/1.0)",
          "Accept": "text/html,application/xhtml+xml",
          "Accept-Language": "ar,en;q=0.8",
        },
      });
    } catch {
      return null;
    } finally {
      clearTimeout(timer);
    }

    // إعادة توجيه؟ بنتحقق من الوجهة في اللفة الجاية.
    if (response.status >= 300 && response.status < 400) {
      const location = response.headers.get("location");
      await response.body?.cancel();
      if (!location || hop === MAX_REDIRECTS) return null;
      let next: string;
      try {
        next = new URL(location, target).toString();
      } catch {
        return null;
      }
      if (next.length > MAX_URL_LENGTH) return null;
      current = next;
      continue;
    }

    if (!response.ok) {
      await response.body?.cancel();
      return null;
    }

    const contentType = (response.headers.get("content-type") ?? "").toLowerCase();
    if (!contentType.includes("text/html") && !contentType.includes("application/xhtml")) {
      await response.body?.cancel();
      return null;
    }

    const declared = Number(response.headers.get("content-length") ?? "0");
    if (Number.isFinite(declared) && declared > MAX_BYTES) {
      await response.body?.cancel();
      return null;
    }

    const html = await readLimited(response);
    if (html === null) return null;
    return { finalUrl: current, html };
  }
  return null;
}

/// قراءة الجسم بحد أقصى MAX_BYTES — مش بنستنى الصفحة كلها لو كبيرة.
async function readLimited(response: Response): Promise<string | null> {
  const body = response.body;
  if (body === null) return "";
  const reader = body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (!value) continue;
      const room = MAX_BYTES - total;
      if (value.byteLength >= room) {
        chunks.push(value.subarray(0, room));
        total = MAX_BYTES;
        break;
      }
      chunks.push(value);
      total += value.byteLength;
    }
  } catch {
    return null;
  } finally {
    try {
      await reader.cancel();
    } catch {
      // خلص خلاص
    }
  }
  const merged = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    merged.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder("utf-8", { fatal: false }).decode(merged);
}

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
