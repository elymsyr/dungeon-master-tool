// newsletter.ts'in Svix imza kontrolü: doğru imza geçer; gövde, zaman ya da
// secret değişirse reddedilir.
//
//   npm run check
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { verifySvix } from './src/newsletter.ts';

const key = Buffer.from('0123456789abcdef0123456789abcdef');
const secret = 'whsec_' + key.toString('base64');
const id = 'msg_1', ts = '1700000000', body = '{"type":"contact.updated"}';
const sig = createHmac('sha256', key).update(`${id}.${ts}.${body}`).digest('base64');
const now = 1700000010;

assert.equal(await verifySvix(secret, id, ts, `v1,${sig}`, body, now), true);
assert.equal(await verifySvix(secret, id, ts, `v1,AAAA v1,${sig}`, body, now), true, 'çoklu imza');
assert.equal(await verifySvix(secret, id, ts, `v1,${sig}`, body + ' ', now), false, 'gövde');
assert.equal(await verifySvix(secret, 'msg_2', ts, `v1,${sig}`, body, now), false, 'id');
assert.equal(await verifySvix(secret, id, ts, `v1,${sig}`, body, now + 600), false, 'eski');
assert.equal(await verifySvix('whsec_' + Buffer.from('x'.repeat(32)).toString('base64'), id, ts, `v1,${sig}`, body, now), false, 'secret');
assert.equal(await verifySvix(secret, id, ts, `v2,${sig}`, body, now), false, 'sürüm');
assert.equal(await verifySvix(secret, id, ts, 'v1,!!bozuk', body, now), false, 'bozuk base64');
assert.equal(await verifySvix(secret, null, ts, `v1,${sig}`, body, now), false, 'başlık yok');
console.log('newsletter OK');
