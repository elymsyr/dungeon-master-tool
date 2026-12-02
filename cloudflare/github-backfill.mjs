// Tek seferlik: bugünkü yıldızları, fork'ları ve "completed" kapatılmış issue'ları DB'ye yazar
// (webhook yalnız değişimde gelir). Kurallar webhook'la aynı githubAction'dan gelir.
// Varsayılan dry-run; yazmak için --apply. GITHUB_TOKEN şart (stargazers listesi token'sız 401 döner).
//
//   GITHUB_TOKEN=$(gh auth token) [eski gh: $(gh config get -h github.com oauth_token)] SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... \
//     node --no-warnings --experimental-transform-types github-backfill.mjs [--apply]
import { callGithubRpc, fetchGithubEmail, githubAction, subjectOf } from './src/github.ts';

const REPO = 'elymsyr/dungeon-master-tool';
const apply = process.argv.includes('--apply');
const { GITHUB_TOKEN: token, SUPABASE_URL: sbUrl, SUPABASE_SERVICE_ROLE_KEY: sbKey } = process.env;
if (!token) {
  console.error('GITHUB_TOKEN gerekli: GITHUB_TOKEN=$(gh auth token) ile çalıştır (eski gh: $(gh config get -h github.com oauth_token)).');
  process.exit(1);
}
if (apply && (!sbUrl || !sbKey)) {
  console.error('--apply için SUPABASE_URL ve SUPABASE_SERVICE_ROLE_KEY gerekli.');
  process.exit(1);
}
const headers = { Accept: 'application/vnd.github+json', Authorization: `Bearer ${token}` };

async function gh(url) {
  const res = await fetch(url.startsWith('http') ? url : `https://api.github.com${url}`, { headers });
  if (!res.ok) throw new Error(`GitHub ${res.status}: ${await res.text()}`);
  const next = /<([^>]+)>;\s*rel="next"/.exec(res.headers.get('link') ?? '')?.[1] ?? null;
  return { body: await res.json(), next };
}
async function all(url) {
  const out = [];
  for (let u = url; u; ) {
    const { body, next } = await gh(u);
    out.push(...body);
    u = next;
  }
  return out;
}

const repository = (await gh(`/repos/${REPO}`)).body;
const actions = [];
for (const sender of await all(`/repos/${REPO}/stargazers?per_page=100`)) {
  const a = githubAction('star', { action: 'created', sender });
  if (a) actions.push(a);
}
// Fork'un sahibi fork'u yapan kişidir (org'a fork'lanmışsa org; o hesap bağlanamaz, zararsız).
for (const fork of await all(`/repos/${REPO}/forks?per_page=100`)) {
  const a = githubAction('fork', { sender: fork.owner });
  if (a) actions.push(a);
}
// Liste cevabında closed_by yok; aday issue'lar tek tek okunur.
const closed = await all(`/repos/${REPO}/issues?state=closed&per_page=100`);
for (const c of closed.filter((i) => !i.pull_request && i.state_reason === 'completed')) {
  const issue = (await gh(`/repos/${REPO}/issues/${c.number}`)).body;
  const a = githubAction('issues', { action: 'closed', sender: issue.closed_by, repository, issue });
  if (a) actions.push(a);
}

// Herkese açık e-postalar (migration 126) olaylardan önce yazılır; olay RPC'si rozeti uygular.
const emails = [];
for (const id of new Set(actions.map(subjectOf))) {
  const email = await fetchGithubEmail(id, token);
  if (email === undefined) console.error(`e-posta okunamadı: ${id}`);
  else if (email) emails.push({ rpc: 'github_set_email', args: { p_github_user_id: id, p_email: email } });
}
actions.unshift(...emails);

for (const a of actions) console.log(a.rpc, JSON.stringify(a.args));
const n = (rpc) => actions.filter((a) => a.rpc === rpc).length;
console.log(`\n${n('github_set_email')} e-posta, ${n('github_sync_star')} yıldız, ${n('github_sync_fork')} fork, ${n('github_issue_completed')} completed issue`);
if (!apply) {
  console.log('dry-run: hiçbir şey yazılmadı. Yazmak için --apply.');
  process.exit(0);
}

let failed = 0;
for (const a of actions) {
  const res = await callGithubRpc(sbUrl, sbKey, a);
  if (!res.ok) {
    failed++;
    console.error(`HATA ${a.rpc} ${JSON.stringify(a.args)}: ${res.status} ${await res.text()}`);
  }
}
console.log(`yazıldı: ${actions.length - failed}, hata: ${failed}`);
process.exit(failed ? 1 : 0);
