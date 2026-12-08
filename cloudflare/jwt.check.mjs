// jwt.ts'in kontrolü: anahtar rotasyonunda bilinmeyen kid bir kez yeniden
// çekilir (ama 30 sn'de birden sık değil) ve aud'u `authenticated` olmayan
// token reddedilir. fetch ve saat sahte.
//
//   npm run check
import assert from 'node:assert/strict';
import { verifyJwt } from './src/jwt.ts';

const URL_ = 'https://x.supabase.co';
const b64 = (b) => Buffer.from(b).toString('base64url');

async function keyPair(kid) {
  const kp = await crypto.subtle.generateKey(
    { name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const jwk = { ...(await crypto.subtle.exportKey('jwk', kp.publicKey)), kid };
  return { kid, priv: kp.privateKey, jwk };
}

async function sign(k, claims) {
  const h = b64(JSON.stringify({ alg: 'ES256', kid: k.kid }));
  const p = b64(JSON.stringify({
    sub: 'u1', exp: Math.floor(now / 1000) + 3600,
    iss: `${URL_}/auth/v1`, aud: 'authenticated', ...claims }));
  const sig = await crypto.subtle.sign(
    { name: 'ECDSA', hash: 'SHA-256' }, k.priv, new TextEncoder().encode(`${h}.${p}`));
  return `${h}.${p}.${b64(new Uint8Array(sig))}`;
}

let now = 1_000_000_000_000;
Date.now = () => now;
let published = [];
let fetches = 0;
globalThis.fetch = async () => {
  fetches++;
  return new Response(JSON.stringify({ keys: published.map((k) => k.jwk) }));
};

const a = await keyPair('a');
const b = await keyPair('b');
published = [a];

assert.equal((await verifyJwt(await sign(a, {}), URL_)).sub, 'u1');
assert.equal(fetches, 1);

await assert.rejects(verifyJwt(await sign(a, { aud: 'other' }), URL_),
  { reason: 'bad_audience' });

// Rotasyon: b yayımlandı, cache hâlâ yalnız a'yı biliyor.
published = [a, b];
now += 10_000; // 30 sn dolmadı → yeniden çekme yok
await assert.rejects(verifyJwt(await sign(b, {}), URL_), { reason: 'no_matching_key' });
assert.equal(fetches, 1);
now += 30_000; // 30 sn doldu, 5 dk TTL dolmadı → bir kez yeniden çeker
assert.equal((await verifyJwt(await sign(b, {}), URL_)).sub, 'u1');
assert.equal(fetches, 2);

console.log('jwt OK');
