// Patreon → Supabase custom OAuth köprüsü.
//
// Supabase `custom:patreon` sağlayıcısı userinfo cevabından düz `sub`
// bekliyor; Patreon ise JSON:API döndürüyor (`data.id`, `data.attributes`)
// ve Supabase'in attribute_mapping'i iç içe yol okuyamıyor. Bu route
// sağlayıcının userinfo_url'i: Supabase'in gönderdiği Patreon access
// token'ı olduğu gibi Patreon'a iletir, cevabı düzleştirir. Sır tutmaz —
// token sahibi yalnızca kendi kimliğini görür.
//
//   POST /patreon/webhook  Patreon members:create|update|delete → rozet tier'ı
//                          patreon_sync_member RPC'si (migration 120) ile yazılır.

import { createHmac, timingSafeEqual } from 'node:crypto';

export interface PatreonEnv {
  SUPABASE_URL: string;
  SUPABASE_SERVICE_ROLE_KEY: string;
  PATREON_WEBHOOK_SECRET?: string; // Patreon portalındaki webhook'un secret'ı
}

const PATREON_IDENTITY =
  'https://www.patreon.com/api/oauth2/v2/identity?fields%5Buser%5D=email,full_name,is_email_verified';

type PatreonIdentity = {
  data?: {
    id?: string;
    attributes?: { email?: string; full_name?: string; is_email_verified?: boolean };
  };
};

export function flattenPatreonIdentity(body: PatreonIdentity): Record<string, unknown> | null {
  const id = body.data?.id;
  if (!id) return null;
  const a = body.data?.attributes ?? {};
  return {
    sub: id,
    name: a.full_name,
    email: a.email,
    email_verified: a.is_email_verified === true,
  };
}

export async function handlePatreonUserinfo(request: Request): Promise<Response> {
  const auth = request.headers.get('Authorization');
  if (request.method !== 'GET' || !auth?.startsWith('Bearer ')) {
    return Response.json({ error: 'unauthorized' }, { status: 401 });
  }
  const upstream = await fetch(PATREON_IDENTITY, { headers: { Authorization: auth } });
  if (!upstream.ok) {
    return Response.json({ error: 'patreon_identity_failed' }, { status: upstream.status });
  }
  const flat = flattenPatreonIdentity(await upstream.json());
  if (!flat) return Response.json({ error: 'patreon_identity_invalid' }, { status: 502 });
  return Response.json(flat);
}

// Campaign 15615504'ün tier id'leri. Sıra önemli: ilk eşleşen (en yüksek) kazanır.
// Free ve Base Supporter ($3) aynı `member` rozetini alır.
const TIER_RANK: [string, string][] = [
  ['30195100', 'ultra'], // Ultra Mega Supporter $25
  ['30195091', 'mystery'], // Mystery Supporter $15
  ['28675997', 'member'], // Base Supporter $3
  ['28007928', 'member'], // Free
];

const MEMBER_EVENTS = new Set(['members:create', 'members:update', 'members:delete']);

/** X-Patreon-Signature: ham gövdenin HMAC-MD5 hex'i. */
export function verifyPatreonSignature(secret: string, sig: string | null, rawBody: string): boolean {
  if (!secret || !sig) return false;
  const enc = new TextEncoder();
  const want = enc.encode(createHmac('md5', secret).update(rawBody).digest('hex'));
  const got = enc.encode(sig.trim().toLowerCase());
  return got.length === want.length && timingSafeEqual(got, want);
}

type MemberEvent = {
  data?: {
    attributes?: { email?: unknown };
    relationships?: {
      user?: { data?: { id?: unknown } };
      currently_entitled_tiers?: { data?: { id?: unknown }[] };
    };
  };
};

/** Üyenin Patreon email'i (küçük harf); DB, hesabı bağlamamış kullanıcıyı bununla eşler. */
export function memberEmail(body: MemberEvent): string | null {
  const e = body.data?.attributes?.email;
  return typeof e === 'string' && e.trim() ? e.trim().toLowerCase() : null;
}

/** Olaydan Patreon user id'si ve rozet tier'ı; tier null = rozet yok. */
export function memberTier(event: string, body: MemberEvent): { userId: string; tier: string | null } | null {
  const rel = body.data?.relationships;
  const userId = rel?.user?.data?.id;
  if (typeof userId !== 'string' || !userId) return null;
  if (event === 'members:delete') return { userId, tier: null };
  // patron_status'a bakılmaz: Free üyeler aktif patron sayılmayabilir, hak ettikleri tier'lar belirleyici.
  const ids = new Set((rel?.currently_entitled_tiers?.data ?? []).map((t) => t.id));
  const hit = TIER_RANK.find(([id]) => ids.has(id));
  return { userId, tier: hit ? hit[1] : null };
}

function json(status: number, body: unknown): Response {
  return Response.json(body, { status });
}

export async function handlePatreonWebhook(request: Request, env: PatreonEnv): Promise<Response> {
  if (request.method !== 'POST') return json(405, { error: 'method_not_allowed' });
  if (!env.PATREON_WEBHOOK_SECRET) return json(503, { error: 'webhook_not_configured' });
  const raw = await request.text();
  if (!verifyPatreonSignature(env.PATREON_WEBHOOK_SECRET, request.headers.get('X-Patreon-Signature'), raw)) {
    return json(401, { error: 'bad_signature' });
  }
  const event = request.headers.get('X-Patreon-Event') ?? '';
  // Diğer olaylar 200 ile yutulur, yoksa Patreon boşuna yeniden dener.
  if (!MEMBER_EVENTS.has(event)) return json(200, { ok: true, ignored: true });

  let body: MemberEvent;
  try {
    body = JSON.parse(raw);
  } catch {
    return json(400, { error: 'bad_json' });
  }
  const m = memberTier(event, body);
  if (!m) return json(200, { ok: true, ignored: true });

  const res = await fetch(`${env.SUPABASE_URL}/rest/v1/rpc/patreon_sync_member`, {
    method: 'POST',
    headers: {
      apikey: env.SUPABASE_SERVICE_ROLE_KEY,
      Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ p_patreon_user_id: m.userId, p_tier: m.tier, p_email: memberEmail(body) }),
  });
  if (!res.ok) {
    console.error('patreon_sync_failed', res.status, await res.text());
    return json(502, { error: 'sync_failed' }); // Patreon yeniden dener
  }
  console.log('patreon_sync', event, m.userId, m.tier);
  return json(200, { ok: true });
}
