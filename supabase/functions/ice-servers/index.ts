// ice-servers — بترجّع قائمة STUN/TURN للتطبيق ببيانات دخول مؤقتة.
//
// ليه دالة على السيرفر ومش قيم ثابتة في التطبيق:
//   * مفتاح حساب TURN (Metered) ما ينفعش يبقى في الـAPK ولا في الريبو: أي حد
//     بيفك الـAPK بياخده ويستهلك الكوتة. المفتاح بيتخزن في أسرار Supabase
//     (Edge Functions → Secrets) وبيتقرا هنا بس.
//   * Metered بيدّي بيانات دخول مؤقتة (username/credential بصلاحية ساعة).
//     التطبيق بياخدها ويستخدمها، ومش بيعرف المفتاح نفسه.
//
// الإعداد (مرة واحدة):
//   supabase secrets set METERED_DOMAIN=xxxxx.metered.live METERED_API_KEY=...
//   supabase functions deploy ice-servers
//
// لو الأسرار مش متظبطة أو الخدمة وقعت: بنرجّع STUN بس مع turn_available=false،
// والتطبيق بيقول للمستخدم إن المكالمة ممكن تفشل على الشبكات المقفولة — أوضح
// من إنه يستخدم TURN ميت ويسيب المستخدم يستنى.

const STUN: Array<{ urls: string | string[] }> = [
  { urls: 'stun:stun.l.google.com:19302' },
  { urls: 'stun:stun1.l.google.com:19302' },
];

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
};

/// صلاحية بيانات الدخول اللي بترجع من Metered (ساعة عندهم). بنخلي التطبيق
/// يجدّد قبلها بدقيقتين، وبنكاش الرد نفسه ٥ دقايق عشان مكالمتين ورا بعض
/// ما يعملوش نداءين.
const CACHE_SECONDS = 300;

type IceServer = { urls: string | string[]; username?: string; credential?: string };

let cache: { at: number; servers: IceServer[] } | null = null;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, 'Content-Type': 'application/json' },
  });
}

/// المفتاح اللي بيرجع من Metered ممكن يكون فيه TURN بـUDP وTCP وTLS.
/// بنرتّبهم: TLS على ٤٤٣ الأول (بيعدّي لما الشبكة تقفل كل حاجة إلا ٤٤٣)،
/// بعده TCP على ٤٤٣، وبعدهم UDP.
function orderUrls(urls: string[]): string[] {
  const score = (url: string): number => {
    const u = url.toLowerCase();
    if (u.startsWith('turns:') && u.includes(':443')) return 0;
    if (u.startsWith('turn:') && u.includes('transport=tcp') && u.includes(':443')) return 1;
    if (u.startsWith('turns:')) return 2;
    if (u.startsWith('turn:') && u.includes('transport=tcp')) return 3;
    return 4;
  };
  return [...new Set(urls)].sort((a, b) => score(a) - score(b));
}

function normalize(raw: unknown): IceServer[] {
  if (!Array.isArray(raw)) return [];
  const out: IceServer[] = [];
  for (const item of raw) {
    if (!item || typeof item !== 'object') continue;
    const server = item as Record<string, unknown>;
    const urlsRaw = server.urls ?? server.url;
    const urls = (Array.isArray(urlsRaw) ? urlsRaw : [urlsRaw])
      .filter((u): u is string => typeof u === 'string' && u.length > 0);
    if (urls.length === 0) continue;
    const username = typeof server.username === 'string' ? server.username : undefined;
    const credential = typeof server.credential === 'string' ? server.credential : undefined;
    if (urls.some((u) => u.startsWith('turn'))) {
      if (!username || !credential) continue; // TURN بلا بيانات دخول مش نافع
      out.push({ urls: orderUrls(urls), username, credential });
    } else {
      out.push({ urls });
    }
  }
  return out;
}

async function fetchMetered(domain: string, apiKey: string): Promise<IceServer[]> {
  const url = `https://${domain}/api/v1/turn/credentials?apiKey=${encodeURIComponent(apiKey)}`;
  const response = await fetch(url, { headers: { Accept: 'application/json' } });
  if (!response.ok) {
    throw new Error(`metered_${response.status}`);
  }
  return normalize(await response.json());
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });

  const domain = (Deno.env.get('METERED_DOMAIN') ?? '').trim();
  const apiKey = (Deno.env.get('METERED_API_KEY') ?? '').trim();

  if (!domain || !apiKey) {
    // إعداد ناقص: STUN بس، وبنقولها بصراحة عشان التطبيق يحذّر المستخدم.
    return json({
      ice_servers: STUN,
      ttl_seconds: 3600,
      turn_available: false,
      reason: 'not_configured',
    });
  }

  const now = Date.now();
  if (cache && now - cache.at < CACHE_SECONDS * 1000) {
    return json({
      ice_servers: [...STUN, ...cache.servers],
      ttl_seconds: CACHE_SECONDS,
      turn_available: cache.servers.length > 0,
    });
  }

  try {
    const servers = await fetchMetered(domain, apiKey);
    if (servers.length === 0) throw new Error('metered_empty');
    cache = { at: now, servers };
    return json({
      ice_servers: [...STUN, ...servers],
      ttl_seconds: CACHE_SECONDS,
      turn_available: true,
    });
  } catch (error) {
    // الخدمة وقعت أو المفتاح غلط: بنرجّع آخر نسخة ناجحة لو موجودة (بيانات
    // الدخول القديمة بتفضل شغالة لحد ما تنتهي صلاحيتها)، وإلا STUN بس.
    const reason = error instanceof Error ? error.message : 'metered_failed';
    if (cache) {
      return json({
        ice_servers: [...STUN, ...cache.servers],
        ttl_seconds: 60,
        turn_available: true,
        reason,
      });
    }
    return json({
      ice_servers: STUN,
      ttl_seconds: 120,
      turn_available: false,
      reason,
    });
  }
});
