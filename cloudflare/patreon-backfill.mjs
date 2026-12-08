// Tek seferlik: kampanyadaki bugünkü üyeleri patreon_memberships'e yazar (webhook yalnız değişimde gelir).
// Tier seçimi webhook'la aynı memberTier'dan gelir. Varsayılan dry-run; yazmak için --apply.
//
//   PATREON_CREATOR_TOKEN=... SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... \
//     node --no-warnings --experimental-transform-types patreon-backfill.mjs [--apply]
import { memberEmail, memberTier } from './src/patreon.ts';

const CAMPAIGN = '15615504';
const apply = process.argv.includes('--apply');
const { PATREON_CREATOR_TOKEN: token, SUPABASE_URL: sbUrl, SUPABASE_SERVICE_ROLE_KEY: sbKey } = process.env;
if (!token || (apply && (!sbUrl || !sbKey))) {
  console.error('PATREON_CREATOR_TOKEN gerekli; --apply için SUPABASE_URL ve SUPABASE_SERVICE_ROLE_KEY de.');
  process.exit(1);
}

const members = [];
let url =
  `https://www.patreon.com/api/oauth2/v2/campaigns/${CAMPAIGN}/members` +
  '?include=user,currently_entitled_tiers&fields%5Bmember%5D=patron_status,email&page%5Bcount%5D=100';
while (url) {
  const res = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
  if (!res.ok) throw new Error(`Patreon ${res.status}: ${await res.text()}`);
  const page = await res.json();
  for (const data of page.data ?? []) {
    const m = memberTier('members:update', { data });
    if (m) members.push({ ...m, email: memberEmail({ data }), status: data.attributes?.patron_status ?? null });
  }
  url = page.links?.next ?? null;
}

const counts = {};
for (const m of members) {
  counts[m.tier ?? 'none'] = (counts[m.tier ?? 'none'] ?? 0) + 1;
  console.log(`${m.userId}\t${m.tier ?? '-'}\t${m.status ?? '-'}\t${m.email ? 'email' : 'email yok'}`);
}
console.log(`\n${members.length} üye`, counts);

if (!apply) {
  console.log('dry-run: hiçbir şey yazılmadı. Yazmak için --apply.');
  process.exit(0);
}

let failed = 0;
for (const m of members) {
  const res = await fetch(`${sbUrl}/rest/v1/rpc/patreon_sync_member`, {
    method: 'POST',
    headers: { apikey: sbKey, Authorization: `Bearer ${sbKey}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ p_patreon_user_id: m.userId, p_tier: m.tier, p_email: m.email }),
  });
  if (!res.ok) {
    failed++;
    console.error(`HATA ${m.userId}: ${res.status} ${await res.text()}`);
  }
}
console.log(`yazıldı: ${members.length - failed}, hata: ${failed}`);
process.exit(failed ? 1 : 0);
