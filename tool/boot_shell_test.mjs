// تست تنفيذي لحارس الإقلاع في غلاف الويب (web/index.html).
//
// الغلاف مش Flutter، فمفيش widget test بيشغّله. هنا بنستخرج السكربت اللي
// جوه `<script id="boot-guard">` وبنشغّله في sandbox (`node:vm`) بـDOM
// مستعار وزمن مسيطر عليه، وبنقيس **سلوكه**: الغلاف بيتشال إمتى، وبيقول
// إيه للمستخدم.
//
// نطاق التغطية: منطق الحارس. **مش** أسماء عناصر المحرك الحقيقية — لو
// Flutter غيّر اسم `flt-scene-host`، التست هيفضل أخضر والغلاف هيتصرف غلط
// على متصفح حقيقي. ده بيتأكد منه على متصفح.
//
// التشغيل:  node tool/boot_shell_test.mjs

import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const html = readFileSync(new URL('../web/index.html', import.meta.url), 'utf8');
const match = html.match(/<script id="boot-guard">([\s\S]*?)<\/script>/);

let failures = 0;
function check(name, condition, detail = '') {
  if (condition) {
    console.log(`ok   ${name}`);
  } else {
    failures++;
    console.log(`FAIL ${name}${detail ? ' — ' + detail : ''}`);
  }
}

if (!match) {
  console.log('FAIL مفيش <script id="boot-guard"> في web/index.html');
  process.exit(1);
}
const source = match[1];

/// تشغيل السكربت بـDOM مستعار وزمن تحت السيطرة.
///
/// [canvasBox] = مقاس الكانفس (`null` = مفيش كانفس).
/// [hostBox]   = مقاس الـhost (`null` = مفيش host).
function run({ canvasBox = null, hostBox = null } = {}) {
  let now = 0;
  let nextId = 1;
  const timers = new Map();
  const classes = new Set();
  const removed = { count: 0 };
  const boot = {
    classList: { add: (c) => classes.add(c) },
    parentNode: { removeChild: () => { removed.count++; } },
  };
  const hint = { textContent: 'بنجهّز التطبيق…' };
  const retry = { style: {} };
  const box = (b) => ({ getBoundingClientRect: () => b });
  const canvas = canvasBox ? box(canvasBox) : null;
  const host = hostBox ? box(hostBox) : null;
  const listeners = {};

  // مطابقة selector حقيقية — عشان لو السكربت اعتمد على الـhost يبان.
  function querySelector(selector) {
    for (const one of selector.split(',').map((s) => s.trim())) {
      if (one.endsWith('canvas')) {
        if (canvas) return canvas;
      } else if (one.startsWith('flt-glass-pane') || one.startsWith('flt-scene-host')) {
        if (host) return host;
      }
    }
    return null;
  }

  const sandbox = {
    document: {
      getElementById: (id) =>
        id === 'boot' ? boot : id === 'boot-hint' ? hint : id === 'boot-retry' ? retry : null,
      querySelector,
    },
    window: { addEventListener: (name, fn) => { listeners[name] = fn; } },
    setTimeout: (fn, ms) => {
      const id = nextId++;
      timers.set(id, { fn, at: now + ms, every: 0 });
      return id;
    },
    setInterval: (fn, ms) => {
      const id = nextId++;
      timers.set(id, { fn, at: now + ms, every: ms });
      return id;
    },
    clearInterval: (id) => { timers.delete(id); },
    clearTimeout: (id) => { timers.delete(id); },
    console,
  };
  vm.createContext(sandbox);
  vm.runInContext(source, sandbox);

  const advance = (ms) => {
    const target = now + ms;
    for (;;) {
      let dueId = null;
      let due = null;
      for (const [id, t] of timers) {
        if (t.at <= target && (due === null || t.at < due.at)) {
          due = t;
          dueId = id;
        }
      }
      if (!due) break;
      now = due.at;
      if (due.every) due.at = now + due.every;
      else timers.delete(dueId);
      due.fn();
    }
    now = target;
  };

  return { advance, classes, hint, retry, listeners, removed, timers };
}

// 1) السكربت موجود (اتأكدنا فوق) — بنسجلها صريح في المخرجات.
check('السكربت <script id="boot-guard"> موجود', true);

// 2) حدث أول إطار بيشيل الغلاف.
{
  const s = run();
  const handler = s.listeners['flutter-first-frame'];
  check('فيه مستمع لحدث flutter-first-frame', typeof handler === 'function');
  if (handler) handler();
  check('حدث أول إطار بيشيل الغلاف', s.classes.has('hidden'));
}

// 3) مؤقّت قصير والكانفس فاضي: الغلاف بيفضل (العيب الأصلي: شاشة سودا).
{
  const s = run({ canvasBox: { width: 0, height: 0 } });
  s.advance(400);
  check('٤٠٠ms وكانفس فاضي: الغلاف مش بيتشال', !s.classes.has('hidden'));
}

// 4) host بمقاس الشاشة من غير كانفس ≠ «مرسوم».
{
  const s = run({ canvasBox: null, hostBox: { width: 400, height: 800 } });
  s.advance(3000);
  check('host بعرض الشاشة من غير كانفس: مش مرسوم والغلاف بيفضل',
    !s.classes.has('hidden'));
}

// 5) كانفس بمقاس حقيقي = مرسوم.
{
  const s = run({ canvasBox: { width: 400, height: 800 } });
  s.advance(1200);
  check('كانفس بمقاس > ٠: الغلاف بيتشال بشبكة الأمان', s.classes.has('hidden'));
}

// 6) السقف (١٢ دقيقة).
{
  const s = run({ canvasBox: { width: 0, height: 0 } });
  s.advance(720000 + 1000);
  check('السقف ومحرك مش مرسوم: الغلاف بيفضل', !s.classes.has('hidden'));

  const drawn = run({ canvasBox: { width: 400, height: 800 } });
  drawn.advance(720000 + 1000);
  check('السقف ومحرك مرسوم: الغلاف بيتشال', drawn.classes.has('hidden'));

  const finished = run();
  finished.listeners['flutter-first-frame']?.();
  finished.advance(720000 + 1000);
  // الإزالة مرة واحدة بس: الـ300ms اللي بعد `hide` بتحصل مرة، والسقف
  // مابيعملش إزالة تانية.
  check('السقف بعد done: مفيش إزالة تانية',
    finished.removed.count <= 1, `removals=${finished.removed.count}`);
}

// 7) نص أول انتظار.
{
  const s = run();
  s.advance(12500);
  check('بعد ١٢ ثانية: «لسه بنحمّل»',
    s.hint.textContent.includes('لسه بنحمّل'), s.hint.textContent);
  check('بعد ١٢ ثانية: الزرار ظاهر', s.retry.style.display === 'inline-block');
}

// 8) انتظار طويل + host موجود + مش مرسوم → توجيه للشاشة الفاضية.
{
  const s = run({ hostBox: { width: 400, height: 800 } });
  s.advance(61000);
  check('٦٠ ثانية + host ومفيش كانفس: «لو الشاشة فاضية»',
    s.hint.textContent.includes('لو الشاشة فاضية'), s.hint.textContent);
}

// 9) انتظار طويل + مفيش host → النص المحايد.
{
  const s = run();
  s.advance(61000);
  check('٦٠ ثانية من غير host: «أطول من المتوقّع»',
    s.hint.textContent.includes('المتوقّع'), s.hint.textContent);
}

// 10) بعد done المؤقّت بيقف.
{
  const s = run();
  s.listeners['flutter-first-frame']?.();
  const before = s.hint.textContent;
  s.advance(61000);
  check('بعد done: مفيش نصوص جديدة', s.hint.textContent === before,
    `بقى: ${s.hint.textContent}`);
}

// 11) مفيش لوم للشبكة في أي نص.
{
  const seen = new Set();
  for (const cfg of [
    {},
    { hostBox: { width: 400, height: 800 } },
    { canvasBox: { width: 0, height: 0 } },
  ]) {
    const s = run(cfg);
    for (const ms of [12500, 61000]) {
      s.advance(ms);
      seen.add(s.hint.textContent);
    }
  }
  const blamesNetwork = [...seen].filter((t) => t.includes('الشبكة'));
  check('مفيش نص بيلوم الشبكة', blamesNetwork.length === 0, blamesNetwork.join(' | '));
}

if (failures > 0) {
  console.error(`\n${failures} فشلوا`);
  process.exit(1);
}
console.log('\nكل تستات حارس الإقلاع نجحت');
