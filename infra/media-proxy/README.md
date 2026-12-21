# Media proxy for Backblaze B2 — ready to deploy, nothing deployed

State as of 2026-12-21 10:20 EET. Cloudflare work was stopped by main before the
Worker code went live: at ~6 MB stored, B2's free egress (3× stored ≈ 19 MB/month)
is far from a problem, so this is a scale optimisation to pick up later, not a fix.

## What is in this folder

- `worker.js` — the Cloudflare Worker (module syntax, no build step).
- `media-read-url.patch` — the exact diff for the edge function.
- `media-read-url.patched.ts` — the same function as a whole file (base: branch
  `feat/media-multi-account`, commit 76a174f).
- `supabase-keepalive_ping.sql` — the keepalive function that IS live (applied
  2026-12-21), plus `.rollback.sql` with the previous definition.

## How the proxy works

Request shape: `https://<worker-host>/<b2-host>/<bucket>/<key...>?<presigned query>`

- `<b2-host>` must match `s3.*.backblazeb2.com`; `<bucket>` must be in the Worker
  binding `ALLOWED_BUCKETS` (comma separated). Anything else is a 403.
- The query string is the B2 SigV4 presigned query that `media-read-url` already
  mints, forwarded unchanged. No B2 keys live in the Worker.
- The Worker checks `X-Amz-Date + X-Amz-Expires` before serving, so the 15-minute
  URL lifetime still holds even on a cache hit.
- Cache key is `https://media-proxy.internal/<host>/<bucket>/<key>` — the
  signature is excluded, so every fresh read-url for the same object is a hit
  instead of a new download from B2. TTL 6 h.
- `Range` requests bypass the cache and stream through untouched (video seeking).

## Deploy steps when it is picked up

1. Create a Cloudflare API token with **Workers Scripts:Edit** (the "Edit
   Cloudflare Workers" template works). Account `3a54f3be5aa3172b6e1750173065946e`
   already has an empty Worker named `media-proxy` (Hello World code).
2. Upload the script:
   `PUT /accounts/{acct}/workers/scripts/media-proxy` with `worker.js` as the
   module and binding `ALLOWED_BUCKETS=abdullah-messenger-media,rasael-media`.
3. Enable the subdomain: `POST /accounts/{acct}/workers/scripts/media-proxy/subdomain`
   with `{"enabled":true}` → the Worker answers on `media-proxy.<sub>.workers.dev`.
4. Deploy the patched `media-read-url` (it behaves exactly as today while
   `MEDIA_CDN_BASE` is unset), then set the secret
   `MEDIA_CDN_BASE=https://media-proxy.<sub>.workers.dev`.
5. Prove: same bytes through the proxy on both buckets (slot 1
   `abdullah-messenger-media`, slot 2 `rasael-media`, both on
   `s3.us-east-005.backblazeb2.com`), a video read with `Range` returning 206, a
   voice note, and B2 bandwidth unchanged for cache hits.
6. Rollback at any point: delete the `MEDIA_CDN_BASE` secret. Reads go straight
   to B2 again, exactly as before.

## Known caveats

- Adding storage slot 3 later means adding its bucket to `ALLOWED_BUCKETS`.
- Cloudflare's free plan allows 100k Worker requests a day; the app's traffic is
  nowhere near that.
- The Cloudflare account's email was changed from a01149396122a@gmail.com (dead
  inbox, unverified) to kaymn7898@gmail.com and verified, because Cloudflare
  refuses Workers and API tokens for unverified accounts.
