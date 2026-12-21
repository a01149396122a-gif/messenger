// media-proxy: serve private Backblaze B2 objects through Cloudflare.
//
// Request shape:  /<b2-host>/<bucket>/<key...>?<presigned query>
// The presigned query is minted by the app's media-read-url function, so no B2
// credentials live in this Worker. We check that the signature is still inside
// its window, then serve from Cloudflare's cache; only a miss (or a range
// request) reaches B2, and B2 traffic from Cloudflare is not billed as egress.
//
// Cache key ignores the signature, so every fresh read-url for the same object
// is a cache hit instead of a new download from B2.

const HOST_RE = /^s3\.[a-z0-9-]+\.backblazeb2\.com$/;
const CACHE_TTL_SECONDS = 6 * 60 * 60;

function forbidden(reason) {
  return new Response(reason, { status: 403, headers: { "content-type": "text/plain" } });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const parts = url.pathname.split("/").filter(Boolean);
    if (parts.length < 3) return new Response("bad request", { status: 400 });

    const [host, bucket, ...keyParts] = parts.map(decodeURIComponent);
    if (!HOST_RE.test(host)) return forbidden("host not allowed");

    const allowed = (env.ALLOWED_BUCKETS || "")
      .split(",")
      .map((s) => s.trim())
      .filter(Boolean);
    if (!allowed.includes(bucket)) return forbidden("bucket not allowed");

    const q = url.searchParams;
    const amzDate = q.get("X-Amz-Date") || "";
    const expires = parseInt(q.get("X-Amz-Expires") || "0", 10);
    const m = amzDate.match(/^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})Z$/);
    if (!m || !expires) return forbidden("not signed");
    const signedAt = Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6]);
    if (Date.now() > signedAt + expires * 1000) return forbidden("expired");

    const keyPath = keyParts.map(encodeURIComponent).join("/");
    const origin = `https://${host}/${bucket}/${keyPath}?${q.toString()}`;
    const range = request.headers.get("range");
    const method = request.method === "HEAD" ? "HEAD" : "GET";

    const cache = caches.default;
    const cacheKey = new Request(
      `https://media-proxy.internal/${host}/${bucket}/${keyPath}`,
      { method: "GET" },
    );

    if (!range && method === "GET") {
      const hit = await cache.match(cacheKey);
      if (hit) {
        const r = new Response(hit.body, hit);
        r.headers.set("x-media-cache", "HIT");
        return r;
      }
    }

    const upstream = await fetch(origin, {
      method,
      headers: range ? { range } : {},
    });

    const headers = new Headers();
    for (const h of [
      "content-type",
      "content-length",
      "etag",
      "last-modified",
      "accept-ranges",
      "content-range",
    ]) {
      const v = upstream.headers.get(h);
      if (v) headers.set(h, v);
    }
    headers.set("x-media-cache", range ? "BYPASS-RANGE" : "MISS");

    if (upstream.status === 200 && method === "GET" && !range) {
      const cacheHeaders = new Headers(headers);
      cacheHeaders.set("cache-control", `public, max-age=${CACHE_TTL_SECONDS}`);
      const toCache = new Response(upstream.clone().body, {
        status: 200,
        headers: cacheHeaders,
      });
      await cache.put(cacheKey, toCache);
      headers.set("cache-control", `public, max-age=${CACHE_TTL_SECONDS}`);
    }

    return new Response(upstream.body, { status: upstream.status, headers });
  },
};
