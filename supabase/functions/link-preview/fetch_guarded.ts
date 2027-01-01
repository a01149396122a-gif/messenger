// الجلب المحمي للدالة link-preview: فحص العنوان (SSRF)، متابعة إعادة
// التوجيه بإيدينا، مهل 5 ثواني، وحد للحجم.

import {
  hostnameIsBlocked,
  ipv4IsBlocked,
  ipv6IsBlocked,
  parseIpv4,
} from "./link_preview.ts";

/// مهلة السلسلة كلها (5 ثواني).
export const TIMEOUT_MS = 5000;
/// أقصى حجم بنقراه من الصفحة.
export const MAX_BYTES = 512 * 1024;
/// أقصى عدد إعادة توجيه.
export const MAX_REDIRECTS = 3;
const MAX_URL_LENGTH = 2048;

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
