// relay_probe — إثبات إن مسار السيرفر الوسيط (TURN) شغال فعلًا.
//
// الفكرة: بنفتح متصفح حقيقي (Chrome) ونعمل اتصال WebRTC بين طرفين جوه نفس
// الصفحة، بـiceTransportPolicy=relay. يعني ممنوع أي اتصال مباشر، وكل الميديا
// لازم تعدّي على TURN. بعد الاتصال بنقرا getStats ونطلع:
//   * نوع candidate-pair اللي الاتصال اختاره (لازم relay)
//   * وقت الاتصال من أول ما بدأنا لحد connected
//   * نوع النقل (tcp/tls على ٤٤٣ لو استخدمنا turns:)
//
// الاستخدام:
//   ICE_JSON='[{"urls":"turns:host:443?transport=tcp","username":"u","credential":"p"}]' \
//     node tools/relay_probe/probe.js
//
// الـcredentials بتتاخد من متغير بيئة، مش من الكود ومش من الريبو.
// لو ICE_JSON مش موجود، بيستخدم openrelay العام (بيانات دخول مشتركة معلنة)
// عشان يبقى فيه فحص أساسي شغال من غير أي سر.

const puppeteer = require('puppeteer-core');

const CHROME = process.env.CHROME_PATH || '/usr/bin/google-chrome';

const DEFAULT_ICE = [{
  urls: [
    'turns:openrelay.metered.ca:443?transport=tcp',
    'turn:openrelay.metered.ca:443?transport=tcp',
  ],
  username: 'openrelayproject',
  credential: 'openrelayproject',
}];

function iceServers() {
  const raw = process.env.ICE_JSON;
  if (!raw) return DEFAULT_ICE;
  const parsed = JSON.parse(raw);
  if (!Array.isArray(parsed) || parsed.length === 0) throw new Error('ICE_JSON must be a non-empty array');
  return parsed;
}

async function run() {
  const servers = iceServers();
  const browser = await puppeteer.launch({
    executablePath: CHROME,
    headless: 'new',
    args: ['--no-sandbox', '--disable-dev-shm-usage', '--disable-gpu', '--single-process'],
  });
  try {
    const page = await browser.newPage();
    await page.goto('about:blank');
    const result = await page.evaluate(async (ice) => {
      const started = performance.now();
      const config = { iceServers: ice, iceTransportPolicy: 'relay' };
      const pc1 = new RTCPeerConnection(config);
      const pc2 = new RTCPeerConnection(config);
      const log = { ice: [], states: [] };

      const both = () => new Promise((resolve) => {
        let n = 0;
        const done = () => { if (++n === 2) resolve(); };
        pc1.onicecandidate = (e) => { if (e.candidate) { pc2.addIceCandidate(e.candidate).catch(() => {}); log.ice.push('local:' + (e.candidate.candidate.split(' typ ')[1] || '')); } };
        pc2.onicecandidate = (e) => { if (e.candidate) { pc1.addIceCandidate(e.candidate).catch(() => {}); } };
        pc1.onicegatheringstatechange = () => { if (pc1.iceGatheringState === 'complete') done(); };
        pc2.onicegatheringstatechange = () => { if (pc2.iceGatheringState === 'complete') done(); };
        setTimeout(done, 8000);
      });

      const connected = new Promise((resolve) => {
        pc1.onconnectionstatechange = () => {
          log.states.push('pc1:' + pc1.connectionState);
          if (pc1.connectionState === 'connected' || pc1.connectionState === 'failed') resolve(pc1.connectionState);
        };
        setTimeout(() => resolve("timeout"), 18000);
      });

      pc1.createDataChannel('probe');
      const offer = await pc1.createOffer();
      await pc1.setLocalDescription(offer);
      await pc2.setRemoteDescription(offer);
      const answer = await pc2.createAnswer();
      await pc2.setLocalDescription(answer);
      await pc1.setRemoteDescription(answer);
      const gathering = both();
      const state = await connected;
      const connectMs = Math.round(performance.now() - started);
      await gathering;

      let pair = null;
      const stats = await pc1.getStats();
      const cands = new Map();
      stats.forEach((r) => {
        if (r.type === 'local-candidate' || r.type === 'remote-candidate') cands.set(r.id, r.candidateType);
      });
      stats.forEach((r) => {
        if (r.type !== 'candidate-pair') return;
        if (!(r.selected || r.nominated || r.state === 'succeeded')) return;
        pair = {
          local: cands.get(r.localCandidateId) || null,
          remote: cands.get(r.remoteCandidateId) || null,
          rtt: r.currentRoundTripTime != null ? Math.round(r.currentRoundTripTime * 1000) : null,
          bytesSent: r.bytesSent || 0,
          bytesReceived: r.bytesReceived || 0,
        };
      });
      pc1.close(); pc2.close();
      return { state, connectMs, pair, candidates: log.ice.slice(0, 6), states: log.states };
    }, servers);

    console.log(JSON.stringify(result, null, 2));
    const ok = result.state === 'connected' && result.pair && result.pair.local === 'relay';
    console.log(ok ? 'RESULT: relay path OK' : 'RESULT: relay path FAILED');
    process.exitCode = ok ? 0 : 1;
  } finally {
    await browser.close();
  }
}

run().catch((error) => {
  console.error('probe error:', error && error.message ? error.message : error);
  process.exitCode = 2;
});
