#!/usr/bin/env node
// قياس كاش الـservice worker (web/sw.js) على بناءين متتاليين.
//
// بيرد على سؤالين بالأرقام، مش بالكلام:
//   1) بعد بناء تاني، الكاش بيكبر ولا بيتشال كاش البناء القديم؟
//   2) زر المسح بيرجّع الرقم لصفر ولا بيسيب حاجة؟
//
// بيشتغل على مجلدين لبناءين (نفس اللي tool/deploy_web.sh بينتجهم: index.html
// فيه ?v=<رقم البناء> وsw.js فيه رقم البناء)، وبيفتحهم في Chrome حقيقي،
// وبيقرا Cache Storage من جوه الصفحة. الرقم اللي بيقيسه هو نفسه اللي
// التطبيق بيعرضه: بيندا `browser_cache_web.dart` المترجم بـdart2js
// (tool/pwa_cache_probe_entry.dart) — نفس الكود اللي زر المسح بيندا عليه.
//
// التشغيل:
//   npm i puppeteer-core
//   node tool/pwa_cache_probe.mjs --a /tmp/pwa-a --b /tmp/pwa-b \
//     --probe /tmp/pwa_probe.js [--chrome /usr/bin/google-chrome] [--max 60]

import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import puppeteer from 'puppeteer-core';

const args = new Map();
for (let i = 2; i < process.argv.length; i += 2) {
  args.set(process.argv[i].replace(/^--/, ''), process.argv[i + 1]);
}

const dirA = args.get('a');
const dirB = args.get('b');
const probeJs = args.get('probe');
const chrome = args.get('chrome') || '/usr/bin/google-chrome';
const maxEntries = Number(args.get('max') || 60);

if (!dirA || !dirB || !probeJs) {
  console.error('محتاج --a و--b و--probe');
  process.exit(2);
}

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.wasm': 'application/wasm',
  '.txt': 'text/plain; charset=utf-8',
};

// الخادم بيخدم البناء اللي في `state.dir` — بنبدّله بين البناءين.
const state = { dir: dirA };

function serve(req, res) {
  const url = new URL(req.url, 'http://localhost');
  // ملفات صناعية: بتمثّل كل الملفات اللي التطبيق بيطلبها (صور، أصول).
  if (url.pathname.startsWith('/gen/')) {
    const body = Buffer.alloc(2048, 65 + (url.pathname.length % 26));
    res.writeHead(200, {
      'content-type': 'application/octet-stream',
      'content-length': String(body.length),
      'cache-control': 'no-store',
    });
    res.end(body);
    return;
  }
  const rel = url.pathname === '/' ? '/index.html' : url.pathname;
  const file = path.join(state.dir, rel);
  if (!file.startsWith(state.dir) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
    res.writeHead(404, { 'content-length': '0' });
    res.end();
    return;
  }
  const body = fs.readFileSync(file);
  const type = MIME[path.extname(file)] || 'application/octet-stream';
  res.writeHead(200, {
    'content-type': type,
    'content-length': String(body.length),
    // زي GitHub Pages: الصفحة نفسها ما تتكاش في كاش المتصفح العادي.
    'cache-control': rel === '/index.html' ? 'no-store' : 'max-age=600',
  });
  res.end(body);
}

const server = http.createServer(serve);

function listen() {
  return new Promise((resolve) => {
    server.listen(0, '127.0.0.1', () => resolve(server.address().port));
  });
}

// الحجم من Cache Storage، بنفس طريقة browser_cache_web.dart (content-length
// الأول، والجسم لو مفيش هيدر).
function measure(page) {
  return page.evaluate(async () => {
    const out = { caches: {}, entries: 0, bytes: 0, urls: [] };
    for (const name of await caches.keys()) {
      const cache = await caches.open(name);
      const requests = await cache.keys();
      let bytes = 0;
      for (const request of requests) {
        const response = await cache.match(request);
        if (!response) continue;
        const declared = response.headers.get('content-length');
        if (declared != null) {
          bytes += parseInt(declared, 10) || 0;
        } else {
          bytes += (await response.blob()).size;
        }
        out.urls.push(request.url);
      }
      out.caches[name] = { entries: requests.length, bytes };
      out.entries += requests.length;
      out.bytes += bytes;
    }
    return out;
  });
}

function fmt(n) {
  if (n < 1024) return `${n} B`;
  if (n < 1024 * 1024) return `${(n / 1024).toFixed(1)} KB`;
  return `${(n / 1024 / 1024).toFixed(2)} MB`;
}

const results = [];
function record(label, m) {
  const row = {
    label,
    caches: Object.keys(m.caches),
    entries: m.entries,
    bytes: m.bytes,
    human: fmt(m.bytes),
  };
  results.push({ ...row, urls: m.urls });
  console.log(
    `${label.padEnd(42)} caches=${JSON.stringify(row.caches)} entries=${row.entries} size=${row.human}`
  );
  return { ...row, urls: m.urls };
}

const failures = [];
function check(ok, message) {
  if (!ok) failures.push(message);
}

async function waitFor(check_, timeoutMs, stepMs = 250) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    if (await check_()) return true;
    await new Promise((r) => setTimeout(r, stepMs));
  }
  return false;
}

const port = await listen();
const origin = `http://127.0.0.1:${port}`;
console.log(`serving ${dirA} / ${dirB} on ${origin}`);

const browser = await puppeteer.launch({
  executablePath: chrome,
  headless: true,
  args: ['--no-sandbox', '--disable-dev-shm-usage'],
});

try {
  const page = await browser.newPage();
  page.on('console', (m) => {
    if (m.type() === 'error') console.log('  [page error]', m.text().slice(0, 200));
  });

  // ── البناء الأول ────────────────────────────────────────────────
  state.dir = dirA;
  await page.goto(`${origin}/index.html`, { waitUntil: 'domcontentloaded' });
  const swReady = await waitFor(
    () =>
      page.evaluate(async () => {
        if (!('serviceWorker' in navigator)) return false;
        const reg = await navigator.serviceWorker.getRegistration();
        return !!(reg && reg.active && navigator.serviceWorker.controller);
      }),
    20000
  );
  check(swReady, 'الـservice worker ماتفعّلش على البناء الأول');

  // تحميل تاني بعد ما الـSW بقى مسيطر: الباندل والخطوط بتتطلب من جديد
  // وبتتكاش (أول تحميل بيسبق تفعيل الـSW، وده طبيعي).
  await page.reload({ waitUntil: 'domcontentloaded' });
  await waitFor(() => page.evaluate(() => !!navigator.serviceWorker.controller), 10000);

  // تحميل أصول التطبيق: بيملأ الكاش زي أول فتح حقيقي.
  await page.evaluate(async () => {
    for (let i = 0; i < 40; i += 1) {
      await fetch(`/gen/asset-${i}.bin`, { cache: 'no-store' }).then((r) => r.arrayBuffer());
    }
  });
  await new Promise((r) => setTimeout(r, 800));
  const first = record('بناء 150: بعد تحميل 40 ملف', await measure(page));
  check(first.caches.length === 1 && first.caches[0] === 'rasael-150', `كاش البناء الأول مش rasael-150: ${first.caches}`);

  // ── البناء التاني ──────────────────────────────────────────────
  state.dir = dirB;
  await page.reload({ waitUntil: 'domcontentloaded' });
  const rotated = await waitFor(
    () =>
      page.evaluate(async () => {
        const names = await caches.keys();
        return names.length === 1 && names[0] === 'rasael-151';
      }),
    25000
  );
  check(rotated, 'كاش البناء القديم ماتشالش بعد بناء جديد');

  await page.evaluate(async () => {
    for (let i = 0; i < 40; i += 1) {
      await fetch(`/gen/asset-${i}.bin`, { cache: 'no-store' }).then((r) => r.arrayBuffer());
    }
  });
  await new Promise((r) => setTimeout(r, 800));
  const second = record('بناء 151: بعد نفس الـ40 ملف', await measure(page));
  check(second.caches.length === 1 && second.caches[0] === 'rasael-151', `كاش البناء التاني مش rasael-151: ${second.caches}`);
  check(
    second.entries <= first.entries + 4,
    `الكاش كبر بين بناءين: ${first.entries} → ${second.entries} مدخل`
  );

  // ── السقف: 200 ملف مختلف ───────────────────────────────────────
  await page.evaluate(async () => {
    for (let i = 0; i < 200; i += 1) {
      await fetch(`/gen/h-${i}.bin`, { cache: 'no-store' }).then((r) => r.arrayBuffer());
    }
  });
  await new Promise((r) => setTimeout(r, 1500));
  const capped = record('بعد 200 ملف: السقف بيشتغل', await measure(page));
  check(capped.entries <= maxEntries, `عدد المدخلات ${capped.entries} أكبر من السقف ${maxEntries}`);
  check(
    !capped.urls.some((u) => u.endsWith('/gen/h-0.bin')),
    'أقدم مدخل (h-0) لسه موجود — الأقدم مش بيتشال الأول'
  );
  check(
    capped.urls.some((u) => u.endsWith('/gen/h-199.bin')),
    'أحدث مدخل (h-199) مش موجود — بنشيل الغلط'
  );

  // ── المسح بكود التطبيق نفسه ────────────────────────────────────
  await page.addScriptTag({ url: '/cache_probe.js' });
  const reportedBefore = await page.evaluate(() => window.rasaelCacheBytes());
  // القياس بعد قراءة التطبيق بالظبط: تحميل سكربت القياس نفسه بيتكاش،
  // فالمقارنة لازم تكون على نفس اللحظة.
  const atRead = await measure(page);
  record('الكاش وقت ما التطبيق قرا الرقم', atRead);
  record('الرقم اللي التطبيق بيعرضه قبل المسح', { caches: [], entries: 0, bytes: reportedBefore });
  check(
    Math.abs(reportedBefore - atRead.bytes) <= 1024,
    `رقم التطبيق ${reportedBefore} مش مطابق لحجم الكاش ${atRead.bytes}`
  );

  await page.evaluate(() => window.rasaelCacheClear());
  await new Promise((r) => setTimeout(r, 500));
  const cleared = record('بعد المسح بزر التطبيق', await measure(page));
  const reportedAfter = await page.evaluate(() => window.rasaelCacheBytes());
  record('الرقم اللي التطبيق بيعرضه بعد المسح', { caches: [], entries: 0, bytes: reportedAfter });
  check(cleared.entries === 0 && cleared.bytes === 0, `المسح ساب ${cleared.entries} مدخل / ${fmt(cleared.bytes)}`);
  check(reportedAfter === 0, `الرقم بعد المسح ${reportedAfter} مش صفر`);

  // ── الملخص ────────────────────────────────────────────────────
  console.log('\n--- summary ---');
  for (const row of results) {
    console.log(`${row.label}: ${row.entries} entries, ${row.human}`);
  }
  if (failures.length) {
    console.log('\nFAILED:');
    for (const f of failures) console.log(' -', f);
    process.exitCode = 1;
  } else {
    console.log('\nALL CHECKS PASSED');
  }
} finally {
  await browser.close();
  server.close();
}
