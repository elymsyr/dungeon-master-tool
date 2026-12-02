// patreon.ts: Patreon JSON:API kimliği Supabase'in beklediği düz `sub`'a iner.
//
//   npm run check
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { flattenPatreonIdentity, memberEmail, memberTier, verifyPatreonSignature } from './src/patreon.ts';

assert.deepEqual(
  flattenPatreonIdentity({
    data: { id: '123', attributes: { email: 'a@b.c', full_name: 'A B', is_email_verified: true } },
  }),
  { sub: '123', name: 'A B', email: 'a@b.c', email_verified: true },
);
assert.equal(flattenPatreonIdentity({ data: { attributes: {} } }), null, 'id yok');

// Webhook imzası: HMAC-MD5 hex.
const secret = 'whsec-test', body = '{"data":{}}';
const sig = createHmac('md5', secret).update(body).digest('hex');
assert.equal(verifyPatreonSignature(secret, sig, body), true);
assert.equal(verifyPatreonSignature(secret, sig.toUpperCase(), body), true, 'büyük harf hex');
assert.equal(verifyPatreonSignature(secret, sig, body + ' '), false, 'gövde');
assert.equal(verifyPatreonSignature('baska', sig, body), false, 'secret');
assert.equal(verifyPatreonSignature(secret, null, body), false, 'başlık yok');
assert.equal(verifyPatreonSignature(secret, 'abc', body), false, 'kısa');

// Tier eşlemesi: en yüksek kazanır; delete ve tier'sız → null.
const ev = (tiers, user = '88') => ({
  data: { relationships: { user: { data: { id: user } }, currently_entitled_tiers: { data: tiers.map((id) => ({ id })) } } },
});
assert.deepEqual(memberTier('members:update', ev(['28007928'])), { userId: '88', tier: 'member' }, 'free');
assert.deepEqual(memberTier('members:update', ev(['28675997'])), { userId: '88', tier: 'member' }, '$3');
assert.deepEqual(memberTier('members:create', ev(['28007928', '30195091'])), { userId: '88', tier: 'mystery' });
assert.deepEqual(memberTier('members:update', ev(['30195091', '30195100'])), { userId: '88', tier: 'ultra' });
assert.deepEqual(memberTier('members:update', ev([])), { userId: '88', tier: null }, 'tier yok');
assert.deepEqual(memberTier('members:update', ev(['999'])), { userId: '88', tier: null }, 'bilinmeyen tier');
assert.deepEqual(memberTier('members:delete', ev(['30195100'])), { userId: '88', tier: null }, 'delete');
assert.equal(memberTier('members:update', { data: {} }), null, 'user yok');
assert.equal(memberEmail({ data: { attributes: { email: ' A@B.c ' } } }), 'a@b.c');
assert.equal(memberEmail({ data: { attributes: { email: '' } } }), null);
assert.equal(memberEmail({ data: {} }), null);
console.log('patreon OK');
