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
