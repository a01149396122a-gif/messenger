// Service worker for the messenger PWA.
//
// القاعدة اللي بتحمي من النسخة القديمة: أي ملف اسمه فيه رقم البناء
// (main.dart.js?v=146 و flutter_bootstrap.js?v=146) بيتخدم من الكاش،
// والاسم بيتغير مع كل بناء — يعني مفتاح كاش جديد، فمستحيل يتخدم باندل قديم.
//
// index.html و version.json بيفضلوا network-first: النسخة المحفوظة بتتخدم
// بس لو النت وقع (زي الأول).
//
// canvaskit والخطوط من gstatic بتتكاش كمان: دي أكبر حاجة في أول فتح
// (canvaskit.wasm لوحده ~5 ميجا)، وكانت بتتدفع من الشبكة كل زيارة.
// اسم ملفات gstatic نفسه فيه نسخة المحرك، فمفيش خطر نسخة قديمة.
//
// ⚠️ ممنوع نضيف هنا أي مسار من غير رقم إصدار في اسمه (زي /assets/ أو
// /canvaskit/): الملفات دي بتفضل بنفس الاسم مع كل بناء، فلو اتكاشت
// للأبد، أول ترقية للمحرك بتشغّل باندل جديد على wasm قديم متكاش عند
// المستخدم = شاشة بيضا. دي بتفضل network-first والكاش شبكة أمان بس.
const CACHE = 'rasael-v3';
const CORE = ['./', './index.html', './manifest.json'];

// ملفات اسمه فيه رقم البناء: تتخدم من الكاش الأول.
const STAMPED = [
  /\/main\.dart\.js\?/,
  /\/flutter_bootstrap\.js\?/,
];

// ملفات المحرك من gstatic (canvaskit + الخطوط).
const CDN_HOSTS = ['www.gstatic.com', 'fonts.gstatic.com'];

const isStamped = (href) => STAMPED.some((re) => re.test(href));
const isCdn = (url) => CDN_HOSTS.indexOf(url.hostname) !== -1;

async function cacheFirst(req) {
  try {
    const cache = await caches.open(CACHE);
    const hit = await cache.match(req);
    if (hit) return hit;
    const res = await fetch(req);
    // بنكاش الردود السليمة بس (200). الـopaque مابنكاشهاش عشان ما نخزّنش
    // 404 مش قادرين نشوفها.
    if (res && res.ok) {
      const copy = res.clone();
      cache.put(req, copy).catch(() => {});
    }
    return res;
  } catch (e) {
    return fetch(req);
  }
}

async function networkFirst(req) {
  try {
    const fresh = await fetch(req, { cache: 'no-store' });
    if (fresh && fresh.ok) {
      const copy = fresh.clone();
      caches.open(CACHE).then((c) => c.put(req, copy)).catch(() => {});
    }
    return fresh;
  } catch (e) {
    const hit = await caches.match(req);
    if (hit) return hit;
    if (req.mode === 'navigate') {
      const shell = await caches.match('./index.html');
      if (shell) return shell;
    }
    throw e;
  }
}

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE)
      .then((c) => c.addAll(CORE).catch(() => {}))
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const keys = await caches.keys();
      await Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k)));
      // باندلات البناءات القديمة: بنسيب أحدث نسختين بس.
      try {
        const cache = await caches.open(CACHE);
        const all = await cache.keys();
        const bundles = all
          .filter((r) => /main\.dart\.js\?/.test(r.url))
          .sort((a, b) => a.url.localeCompare(b.url));
        const extra = bundles.slice(0, Math.max(0, bundles.length - 2));
        await Promise.all(extra.map((r) => cache.delete(r)));
      } catch (e) {
        // التنضيف مش حرج
      }
      await self.clients.claim();
    })()
  );
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;

  let url;
  try {
    url = new URL(req.url);
  } catch (e) {
    return;
  }

  const sameOrigin = url.origin === self.location.origin;
  // طلبات السيرفر (Supabase) والمصادقة ما بتتلمسش خالص: الرد الحقيقي بس.
  if (!sameOrigin && !isCdn(url)) return;
  if (req.headers.has('authorization')) return;

  if (req.mode === 'navigate') {
    event.respondWith(networkFirst(req));
    return;
  }
  if (sameOrigin && isStamped(url.href)) {
    event.respondWith(cacheFirst(req));
    return;
  }
  if (!sameOrigin && isCdn(url)) {
    event.respondWith(cacheFirst(req));
    return;
  }
  event.respondWith(networkFirst(req));
});

