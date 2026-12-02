// GitHub repo webhook'u → topluluk rozetleri (migration 122).
//
//   POST /github/webhook  star:created|deleted      → github_sync_star
//                         fork                      → github_sync_fork
//                         issues:closed (completed) → github_issue_completed
//
// Issue yalnız repo sahibi "completed" olarak kapattıysa ve açan kişi sahibin
// kendisi ya da bot değilse sayılır. Webhook repo ayarlarından kurulur
// (content type application/json, olaylar: Stars + Forks + Issues).
// Watches seçilmez: yalnız yıldızlamada gelir, geri almada gelmez.

import { createHmac, timingSafeEqual } from 'node:crypto';

export interface GithubEnv {
  SUPABASE_URL: string;
  SUPABASE_SERVICE_ROLE_KEY: string;
  GITHUB_WEBHOOK_SECRET?: string; // repo → Settings → Webhooks'taki secret
}

/** X-Hub-Signature-256: `sha256=` + ham gövdenin HMAC-SHA256 hex'i. */
export function verifyGithubSignature(secret: string, sig: string | null, rawBody: string): boolean {
  if (!secret || !sig) return false;
  const enc = new TextEncoder();
  const want = enc.encode('sha256=' + createHmac('sha256', secret).update(rawBody).digest('hex'));
  const got = enc.encode(sig.trim().toLowerCase());
  return got.length === want.length && timingSafeEqual(got, want);
}

type GhUser = { id?: unknown; login?: unknown; type?: unknown };
export type GithubEvent = {
  action?: string;
  sender?: GhUser;
  repository?: { owner?: GhUser };
  issue?: { number?: unknown; state_reason?: unknown; user?: GhUser; pull_request?: unknown };
};

export type GithubAction =
  | { rpc: 'github_sync_star'; args: { p_github_user_id: string; p_login: string | null; p_starred: boolean } }
  | { rpc: 'github_sync_fork'; args: { p_github_user_id: string; p_login: string | null } }
  | { rpc: 'github_issue_completed'; args: { p_issue_number: number; p_author_id: string; p_author_login: string | null } };

const idOf = (u?: GhUser) => (typeof u?.id === 'number' ? String(u.id) : null);
const loginOf = (u?: GhUser) => (typeof u?.login === 'string' ? u.login : null);

/** Olaydan yapılacak RPC; rozeti etkilemeyen olaylarda null. */
export function githubAction(event: string, body: GithubEvent): GithubAction | null {
  if (event === 'star' && (body.action === 'created' || body.action === 'deleted')) {
    const id = idOf(body.sender);
    if (!id) return null;
    return {
      rpc: 'github_sync_star',
      args: { p_github_user_id: id, p_login: loginOf(body.sender), p_starred: body.action === 'created' },
    };
  }
  // Fork'u yapan sender; fork silinince olay gelmez, rozet kalıcı.
  if (event === 'fork') {
    const id = idOf(body.sender);
    return id ? { rpc: 'github_sync_fork', args: { p_github_user_id: id, p_login: loginOf(body.sender) } } : null;
  }
  if (event === 'issues' && body.action === 'closed') {
    const issue = body.issue;
    const owner = idOf(body.repository?.owner);
    const author = idOf(issue?.user);
    if (
      !issue || issue.pull_request || issue.state_reason !== 'completed' ||
      typeof issue.number !== 'number' || !owner || !author ||
      idOf(body.sender) !== owner || author === owner || issue.user?.type === 'Bot'
    ) {
      return null;
    }
    return {
      rpc: 'github_issue_completed',
      args: { p_issue_number: issue.number, p_author_id: author, p_author_login: loginOf(issue.user) },
    };
  }
  return null;
}

/** Service role ile RPC'yi çağırır; backfill de kullanır. */
export async function callGithubRpc(sbUrl: string, sbKey: string, a: GithubAction): Promise<Response> {
  return fetch(`${sbUrl}/rest/v1/rpc/${a.rpc}`, {
    method: 'POST',
    headers: { apikey: sbKey, Authorization: `Bearer ${sbKey}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(a.args),
  });
}

function json(status: number, body: unknown): Response {
  return Response.json(body, { status });
}

export async function handleGithubWebhook(request: Request, env: GithubEnv): Promise<Response> {
  if (request.method !== 'POST') return json(405, { error: 'method_not_allowed' });
  if (!env.GITHUB_WEBHOOK_SECRET) return json(503, { error: 'webhook_not_configured' });
  const raw = await request.text();
  if (!verifyGithubSignature(env.GITHUB_WEBHOOK_SECRET, request.headers.get('X-Hub-Signature-256'), raw)) {
    return json(401, { error: 'bad_signature' });
  }
  let body: GithubEvent;
  try {
    body = JSON.parse(raw);
  } catch {
    return json(400, { error: 'bad_json' });
  }
  // ping ve ilgisiz olaylar 200 ile yutulur.
  const a = githubAction(request.headers.get('X-GitHub-Event') ?? '', body);
  if (!a) return json(200, { ok: true, ignored: true });

  const res = await callGithubRpc(env.SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, a);
  if (!res.ok) {
    console.error('github_sync_failed', res.status, await res.text());
    return json(502, { error: 'sync_failed' }); // GitHub'dan elle "Redeliver"
  }
  console.log('github_sync', a.rpc, JSON.stringify(a.args));
  return json(200, { ok: true });
}
