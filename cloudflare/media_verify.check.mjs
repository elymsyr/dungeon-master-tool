// media_verify.ts: onaylanan medyayı R2'ye karşı sınıflar, yanlış bucket'ta durur.
//
//   npm run check
import assert from 'node:assert/strict';
import { planMediaVerify } from './src/media_verify.ts';

const bucket = new Map([
  ['worlds/w/aa.png', 100],
  ['worlds/w/bb.png', 200],
  ['worlds/w/old.png', 50],
]);
const head = async (k) => (bucket.has(k) ? { size: bucket.get(k) } : null);
const row = (r2_key, bytes, canary = false) => ({ r2_key, bytes, canary });

// Var ve boyutu tutan ok; yok ya da boyutu tutmayan bad; kanarya sınıflanmaz.
let p = await planMediaVerify(
  [row('worlds/w/old.png', 50, true), row('worlds/w/aa.png', 100), row('worlds/w/bb.png', 999), row('worlds/w/cc.png', 5)],
  head,
);
assert.equal(p.abort, null);
assert.deepEqual(p.ok, ['worlds/w/aa.png']);
assert.deepEqual(p.bad, ['worlds/w/bb.png', 'worlds/w/cc.png']);

// PostgREST bigint'i sayı ya da string verebilir.
p = await planMediaVerify([row('worlds/w/aa.png', '100')], head);
assert.deepEqual(p.ok, ['worlds/w/aa.png']);

// Kanarya yoksa (yanlış bucket) hiçbir şey yazılmaz.
p = await planMediaVerify([row('worlds/w/gone.png', 1, true), row('worlds/w/cc.png', 5)], head);
assert.match(p.abort, /^canary_missing/);
assert.deepEqual([p.ok, p.bad], [[], []]);

// İlk tur (kanarya yok): her şey "yok" çıkarsa silme yok; az sayıda sahte satır silinir.
const many = Array.from({ length: 11 }, (_, i) => row(`worlds/w/x${i}.png`, 1));
p = await planMediaVerify(many, head);
assert.match(p.abort, /^first_run_all_missing/);
p = await planMediaVerify(many.slice(0, 3), head);
assert.equal(p.abort, null);
assert.equal(p.bad.length, 3);

// HEAD hatası satırı bu tura bırakır.
p = await planMediaVerify([row('worlds/w/aa.png', 100), row('worlds/w/err.png', 1)], async (k) => {
  if (k.includes('err')) throw new Error('r2 down');
  return head(k);
});
assert.deepEqual([p.ok, p.bad], [['worlds/w/aa.png'], []]);

console.log('media_verify.check OK');
