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
//
// ── كاش لكل باندل + سقف للمدخلات (2026-12-21، البصمة 2026-12-27) ────
// الكاش اسمه `rasael-<بصمة الباندل>`. البصمة (أول ١٢ حرف من sha256
// main.dart.js) بتتحط في الملف ده وقت النشر (tool/deploy_web.sh
// وscripts/publish_preview.sh بيبدّلوا العلامة اللي تحت)، فالسكريبت نفسه
// بيتغيّر مع الباندل: المتصفح بيعمل تحديث للـSW، و`activate` بيمسح كاش
// البصمة القديمة. يعني كاش المستخدم بيفضل قد الباندل الحالي — مش بيكبر
// مع كل بناء وخلاص.
//
// ولأن الاسم بصمة مش رقم بناء: الباندل اللي ما اتغيّرش بيفضل بنفس الكاش
// ونفس العنوان، فمفيش تنزيل متكرر (كان كل نشر بينزّل 1.73 ميجا تاني).
//
// وفوق كده سقف لعدد المدخلات ([MAX_ENTRIES]): أي ملف بيتفتح بيتضاف، فمن
// غير سقف الكاش بيكبر على جهاز المستخدم للأبد. أول ما نعدّي السقف بنشيل
// الأقدم (ترتيب الإدخال في الـCache هو ترتيب الإضافة)، وبنحمي ملفات
// الإقلاع عشان التطبيق يفضل بيفتح من غير نت.
const CACHE_PREFIX = 'rasael-';
const CORE = ['./', './index.html', './manifest.json'];

// ملفات اسمه فيه رقم البناء: تتخدم من الكاش الأول.
const STAMPED = [
  /\/main\.dart\.js\?/,
  /\/flutter_bootstrap\.js\?/,
];

// ملفات المحرك من gstatic (canvaskit + الخطوط).
const CDN_HOSTS = ['www.gstatic.com', 'fonts.gstatic.com'];

// سقف عدد المدخلات في كاش البناء الواحد. التطبيق العادي بيسيب حوالي 20
// مدخل (باندل + محرك + خطوط + أيقونات)، فـ60 سقف واسع ومقفول.
const MAX_ENTRIES = 60;

// العلامة اللي tool/deploy_web.sh بيبدّلها برقم البناء. مكتوبة مقطّعة
// (__SW_ + BUILD__) عشان سكربت النشر ما يلاقيش النص ده في المقارنة
// اللي تحت ويبدّله هو كمان.
const STAMPED_BUILD = '__SW_BUILD__';
const PLACEHOLDER = '__SW_' + 'BUILD__';

function buildFromScriptUrl() {
  try {
    const value = new URL(self.location.href).searchParams.get('v');
    return value && /^[A-Za-z0-9._-]{1,24}$/.test(value) ? value : '';
  } catch (e) {
    return '';
  }
}

// لو الملف ماتبدّلش وقت النشر (تشغيل محلي): ?v= في رابط التسجيل، وإلا 'dev'.
const BUILD =
  STAMPED_BUILD === PLACEHOLDER
    ? buildFromScriptUrl() || 'dev'
    : /^[A-Za-z0-9._-]{1,24}$/.test(STAMPED_BUILD)
      ? STAMPED_BUILD
      : 'dev';

const CACHE = CACHE_PREFIX + BUILD;

const isStamped = (href) => STAMPED.some((re) => re.test(href));
const isCdn = (url) => CDN_HOSTS.indexOf(url.hostname) !== -1;

// ── سقف المدخلات ────────────────────────────────────────────────────
// البصمة اللي في آخر الـquery (main.dart.js?v=<أول ١٢ من sha256 الباندل>).
//
// البصمة دي مش رقم بناء: نفس الباندل بيطلع نفس البصمة، فالعنوان ما
// بيتغيّرش بين نشرين والباندل ما اتغيّرش — وده اللي بيمنع تنزيل 1.73
// ميجا تاني بعد كل نشر. (كان رقم البناء لحد 2026-12-27.)
const stampOf = (href) => {
  const match = /[?&]v=([A-Za-z0-9._-]+)/.exec(href);
  return match ? match[1] : '';
};

const coreUrls = () => new Set(CORE.map((p) => new URL(p, self.location.href).href));

// باندل البناء الحالي: هو اللي التطبيق هيفتح بيه لو النت وقع، فمش بيتشال.
// (البصمة نص مش رقم، فمفيش «الأحدث» بالمقارنة — اللي بنحميه هو الحالي.)
function liveBundle(requests) {
  const live = requests.find((r) => stampOf(r.url) === BUILD);
  return live || requests[requests.length - 1];
}

async function trimCache(cache) {
  const keys = await cache.keys();
  const extra = keys.length - MAX_ENTRIES;
  if (extra <= 0) return;

  const keep = coreUrls();
  const bundles = keys.filter((r) => /\/main\.dart\.js\?/.test(r.url));
  if (bundles.length) keep.add(liveBundle(bundles).url);

  // keys() بترجع بترتيب الإضافة: الأقدم الأول.
  let removed = 0;
  for (const request of keys) {
    if (removed >= extra) break;
    if (keep.has(request.url)) continue;
    await cache.delete(request);
    removed += 1;
  }
}

// كتابة متسلسلة: كذا رد بيتكتبوا في نفس اللحظة ما ينفعش كلهم يعدّوا
// السقف مع بعض.
let trimQueue = Promise.resolve();

function putBounded(cache, request, response) {
  trimQueue = trimQueue
    .then(() => cache.put(request, response))
    .then(() => trimCache(cache))
    .catch(() => {});
  return trimQueue;
}

async function cacheFirst(req) {
  try {
    const cache = await caches.open(CACHE);
    const hit = await cache.match(req);
    if (hit) return hit;
    const res = await fetch(req);
    // بنكاش الردود السليمة بس (200). الـopaque مابنكاشهاش عشان ما نخزّنش
    // 404 مش قادرين نشوفها.
    if (res && res.ok) putBounded(cache, req, res.clone());
    return res;
  } catch (e) {
    return fetch(req);
  }
}

async function networkFirst(req) {
  try {
    const fresh = await fetch(req, { cache: 'no-store' });
    if (fresh && fresh.ok) {
      // النسخة بتتعمل هنا فورًا: لو استنينا لحد ما الكاش يفتح، المتصفح
      // يكون بدأ يقرا الجسم الأصلي وclone() بترمي.
      const copy = fresh.clone();
      caches
        .open(CACHE)
        .then((c) => putBounded(c, req, copy))
        .catch(() => {});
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

// ── ليه مفيش skipWaiting ولا clients.claim (2026-12-25) ───────────────
// كان في `.then(() => self.skipWaiting())` في install و`clients.claim()`
// في activate. النتيجة: أي بناء جديد كان بياخد تحكم في **تاب شغال**،
// والمستخدم كان بيشوف شاشة البوت («بنجهّز التطبيق») في نص استخدامه —
// من غير ما يعمل حاجة (اتشافت في الجرد: 105540).
//
// دلوقتي الـSW الجديد بيستنى في `waiting` لحد ما كل تابات النسخة القديمة
// تتقفل، وبيتفعّل في الفتح الجاي. التطبيق لسه عارف إن فيه تحديث عن طريق
// `update.json` والـin-app updater — اللي بيتعطّل هنا هو **التبديل في نص
// الجلسة** بس.
//
// ⚠️ ممنوع ترجّع `skipWaiting()` هنا: التحديث الفوري مش أغلى من إن
// الاستخدام يتقطع. لو احتجت تفعيل يدوي يوم من الأيام، اعمله برسالة من
// الصفحة (`postMessage`) بعد ما المستخدم يوافق — مش تلقائي في install.
self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE)
      .then((c) => c.addAll(CORE).catch(() => {}))
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      // كل كاش بناء قديم (rasael-*) بيتشال. كاش أي حاجة تانية على نفس
      // الأصل مش بتاعتنا، فمش بنلمسها.
      const keys = await caches.keys();
      await Promise.all(
        keys
          .filter((k) => k.indexOf(CACHE_PREFIX) === 0 && k !== CACHE)
          .map((k) => caches.delete(k))
      );
      // كاش البناء الحالي ممكن يكون كبير من جلسة سابقة لنفس البناء.
      try {
        await trimCache(await caches.open(CACHE));
      } catch (e) {
        // التنضيف مش حرج
      }
      // مفيش `clients.claim()` عن قصد: الـSW الجديد ما بياخدش تحكم في
      // تاب شغال (شوف الكومنت فوق install). التابات الجديدة بتاخده لوحدها.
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

// ── إشعارات الويب ────────────────────────────────────────────────────
//
// الـservice worker ده هو اللي بيعرض إشعار الويب، مش التطبيق: التطبيق
// (Flutter) مش بيقدر يعرض إشعار والمتصفح مقفول. القاعدتين اللي تحت هما
// اللي بيخلوا الإشعار يظهر أصلًا، والدوس عليه يفتح المحادثة الصح.

// push: السيرفر بيبعت {notification:{title,body}, data:{chat_id,...}}.
// إشعار واحد لكل محادثة (tag) زي أندرويد بالظبط: رسالة جديدة بتستبدل
// القديمة بدل ما الدرج يتكدس.
self.addEventListener('push', (event) => {
  let payload = {};
  try {
    payload = event.data ? event.data.json() : {};
  } catch (e) {
    payload = {};
  }
  const notification = payload.notification || {};
  const data = payload.data || {};
  const chatId = String(data.chat_id || data.conversation_id || '');
  const silent = String(data.silent || '') === '1';
  const title = notification.title || data.sender_name || 'رسالة جديدة';
  const body = notification.body || data.body || 'رسالة جديدة';

  event.waitUntil(
    self.registration.showNotification(title, {
      body,
      tag: chatId ? 'chat_' + chatId : 'chat',
      // نفس الرسالة في نفس المحادثة بتحدّث الإشعار من غير رنّة تانية
      renotify: false,
      silent,
      icon: 'icons/Icon-192.png',
      badge: 'icons/Icon-192.png',
      data: {
        chatId,
        messageId: String(data.message_id || ''),
        seq: String(data.seq || ''),
      },
    })
  );
});

// notificationclick: بيفتح المحادثة الصح.
//   - التطبيق مفتوح في تاب: بنركّز عليه ونبعتله المحادثة (أسرع من إعادة تحميل).
//   - التطبيق مقفول: بنفتحه على ?chat=<id> والتطبيق بيقراها عند الإقلاع.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const payload = event.notification.data || {};
  const chatId = String(payload.chatId || '');

  event.waitUntil(
    (async () => {
      const windows = await self.clients.matchAll({
        type: 'window',
        includeUncontrolled: true,
      });
      for (const client of windows) {
        if (client.url.indexOf(self.location.origin) !== 0) continue;
        client.postMessage({ type: 'open-chat', chatId });
        if ('focus' in client) return client.focus();
      }
      const url = new URL('./', self.location.href);
      if (chatId) url.searchParams.set('chat', chatId);
      return self.clients.openWindow(url.href);
    })()
  );
});
