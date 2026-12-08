// Bülten ↔ Resend köprüsü. Resend anahtarı yalnız burada (worker secret)
// yaşar; Supabase'in elinde sadece NEWSLETTER_TOKEN var ve o token yalnızca
// tek bir kişiyi ekleyip çıkarabilir — mail gönderemez, listeyi okuyamaz.
//
//   POST /newsletter/sync     Supabase trigger'ı (118): {op:'add'|'remove', email}
//   POST /newsletter/webhook  Resend (Svix imzalı): abonelikten çıkan / silinen
//                             kişinin satırını tablodan siler.

export interface NewsletterEnv {
  SUPABASE_URL: string;
  SUPABASE_SERVICE_ROLE_KEY: string;
  NEWSLETTER_TOKEN?: string; // Supabase Vault'ta da duruyor (dmt_newsletter_token)
  RESEND_API_KEY?: string; // Full access — contacts API bunu istiyor
  RESEND_SEGMENT_ID?: string; // opsiyonel
  RESEND_WEBHOOK_SECRET?: string; // whsec_...
}

const EMAIL_RE = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
const MAX_SKEW_S = 5 * 60;

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

async function tokenOk(request: Request, expected?: string): Promise<boolean> {
  if (!expected || expected.length < 16) return false;
  const header = request.headers.get('Authorization') ?? '';
  if (!header.startsWith('Bearer ')) return false;
  const enc = new TextEncoder();
  const [given, wanted] = await Promise.all([
    crypto.subtle.digest('SHA-256', enc.encode(header.slice(7))),
    crypto.subtle.digest('SHA-256', enc.encode(expected)),
  ]);
  return crypto.subtle.timingSafeEqual(given, wanted);
}

export async function handleNewsletterSync(
  request: Request,
  env: NewsletterEnv,
): Promise<Response> {
  if (request.method !== 'POST') return json(405, { error: 'method_not_allowed' });
  if (!(await tokenOk(request, env.NEWSLETTER_TOKEN))) {
    return json(401, { error: 'auth_required' });
  }
  if (!env.RESEND_API_KEY) return json(503, { error: 'resend_not_configured' });

  let body: { op?: unknown; email?: unknown };
  try {
    body = await request.json();
  } catch {
    return json(400, { error: 'bad_json' });
  }
  const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : '';
  if (email.length > 254 || !EMAIL_RE.test(email)) {
    return json(400, { error: 'invalid_email' });
  }

  const headers = {
    Authorization: `Bearer ${env.RESEND_API_KEY}`,
    'Content-Type': 'application/json',
  };
  let res: Response;
  if (body.op === 'add') {
    res = await fetch('https://api.resend.com/contacts', {
      method: 'POST',
      headers,
      body: JSON.stringify({
        email,
        ...(env.RESEND_SEGMENT_ID ? { segments: [{ id: env.RESEND_SEGMENT_ID }] } : {}),
      }),
    });
  } else if (body.op === 'remove') {
    // encodeURIComponent: '/', '?', '#' başka bir Resend ucuna gitmesin.
    res = await fetch(`https://api.resend.com/contacts/${encodeURIComponent(email)}`, {
      method: 'DELETE',
      headers,
    });
  } else {
    return json(400, { error: 'invalid_op' });
  }
  if (!res.ok) {
    console.error('resend_sync_failed', body.op, res.status, await res.text());
    return json(502, { error: 'resend_failed', status: res.status });
  }
  return json(200, { ok: true });
}

function b64decode(s: string): Uint8Array {
  return Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
}

/** Svix imzası: base64(HMAC-SHA256(secret, `${id}.${ts}.${body}`)), başlıkta
 *  boşlukla ayrılmış `v1,<sig>` listesi. `nowS` test için. */
export async function verifySvix(
  secret: string,
  id: string | null,
  ts: string | null,
  sigHeader: string | null,
  rawBody: string,
  nowS = Math.floor(Date.now() / 1000),
): Promise<boolean> {
  if (!id || !ts || !sigHeader || !secret.startsWith('whsec_')) return false;
  const t = Number(ts);
  if (!Number.isFinite(t) || Math.abs(nowS - t) > MAX_SKEW_S) return false;
  const key = await crypto.subtle.importKey(
    'raw',
    b64decode(secret.slice('whsec_'.length)),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['verify'],
  );
  const signed = new TextEncoder().encode(`${id}.${ts}.${rawBody}`);
  for (const part of sigHeader.split(' ')) {
    const [ver, sig] = part.split(',', 2);
    if (ver !== 'v1' || !sig) continue;
    let bytes: Uint8Array;
    try {
      bytes = b64decode(sig);
    } catch {
      continue;
    }
    // subtle.verify sabit zamanlı karşılaştırır.
    if (await crypto.subtle.verify('HMAC', key, bytes, signed)) return true;
  }
  return false;
}

export async function handleResendWebhook(
  request: Request,
  env: NewsletterEnv,
): Promise<Response> {
  if (request.method !== 'POST') return json(405, { error: 'method_not_allowed' });
  if (!env.RESEND_WEBHOOK_SECRET) return json(503, { error: 'webhook_not_configured' });
  const raw = await request.text();
  const ok = await verifySvix(
    env.RESEND_WEBHOOK_SECRET,
    request.headers.get('svix-id'),
    request.headers.get('svix-timestamp'),
    request.headers.get('svix-signature'),
    raw,
  );
  if (!ok) return json(401, { error: 'bad_signature' });

  let event: { type?: string; data?: { email?: unknown; unsubscribed?: unknown } };
  try {
    event = JSON.parse(raw);
  } catch {
    return json(400, { error: 'bad_json' });
  }
  const gone =
    event.type === 'contact.deleted' ||
    (event.type === 'contact.updated' && event.data?.unsubscribed === true);
  const email =
    typeof event.data?.email === 'string' ? event.data.email.trim().toLowerCase() : '';
  // Diğer olaylar 200 ile yutulur, yoksa Resend boşuna yeniden dener.
  if (!gone || !email) return json(200, { ok: true, ignored: true });

  // Satır silinince 118'in trigger'ı Resend'deki kişiyi de siler; kişi zaten
  // silinmişse o istek 404 alır, zararsız.
  const res = await fetch(
    `${env.SUPABASE_URL}/rest/v1/newsletter_subscribers?email=eq.${encodeURIComponent(email)}`,
    {
      method: 'DELETE',
      headers: {
        apikey: env.SUPABASE_SERVICE_ROLE_KEY,
        Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`,
      },
    },
  );
  if (!res.ok) {
    console.error('newsletter_webhook_delete_failed', res.status, await res.text());
    return json(502, { error: 'delete_failed' }); // Resend yeniden dener
  }
  return json(200, { ok: true });
}
