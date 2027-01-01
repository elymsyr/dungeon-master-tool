// node --test cloudflare/share/test/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import worker from '../src/worker.js';

const env = { SUPABASE_URL: 'https://x.test', SUPABASE_ANON_KEY: 'anon' };
const CODE = '0123456789ab';
const row = {
  listing_id: 'l1', item_type: 'world', title: '<script>alert(1)</script>',
  description: 'a "quote"', owner_username: 'eren', content_rating: 'all',
  cover_image_b64: Buffer.from('png').toString('base64'),
};

function call(path, { rows = [row], status = 200, lang } = {}) {
  globalThis.fetch = async () => Response.json(rows, { status });
  const headers = lang ? { 'accept-language': lang } : {};
  return worker.fetch(new Request(`https://dungeon-master-tool.com${path}`, { headers }), env);
}

test('page escapes user text and links into the app', async () => {
  const res = await call(`/w/${CODE}`);
  const html = await res.text();
  assert.equal(res.status, 200);
  assert.ok(!html.includes('<script>'));
  assert.ok(html.includes('&lt;script&gt;'));
  assert.ok(html.includes(`com.elymsyr.dungeonmastertool://w/${CODE}`));
  assert.ok(html.includes(`/w/${CODE}/cover.png`));
  assert.ok(html.includes('>Add this world</a>'));
});

test('turkish visitors get turkish', async () => {
  const html = await (await call(`/w/${CODE}`, { lang: 'tr-TR,tr;q=0.9' })).text();
  assert.ok(html.includes('Bu dünyayı kendine ekle'));
});

test('cover is served as png, hidden for mature', async () => {
  const res = await call(`/w/${CODE}/cover.png`);
  assert.equal(res.headers.get('content-type'), 'image/png');
  assert.equal(await res.text(), 'png');
  const mature = { rows: [{ ...row, content_rating: 'mature' }] };
  assert.equal((await call(`/w/${CODE}/cover.png`, mature)).status, 404);
  assert.ok(!(await (await call(`/w/${CODE}`, mature)).text()).includes('og:image'));
});

test('unknown, malformed and failing lookups', async () => {
  assert.equal((await call(`/w/${CODE}`, { rows: [] })).status, 404);
  assert.equal((await call('/w/nope')).status, 404);
  assert.equal((await call(`/w/${CODE}/x/y`)).status, 404);
  assert.equal((await call(`/w/${CODE}`, { status: 500 })).status, 502);
});

test('assetlinks names the android app', async () => {
  const [entry] = await (await call('/.well-known/assetlinks.json')).json();
  assert.equal(entry.target.package_name, 'com.elymsyr.dungeon_master_tool');
});

test('only the listed assets are proxied', async () => {
  const ok = await call('/w/_/icon.png');
  assert.equal(ok.headers.get('content-type'), 'image/png');
  assert.equal((await call('/w/_/constructor')).status, 404);
});

test('non-world links keep the open-in-app button', async () => {
  const res = await call('/w/0123456789ab', { rows: [{ listing_id: 'l1', item_type: 'package', title: 'P' }] });
  assert.ok((await res.text()).includes('Open in <span lang="en">Behind Goblin</span>'));
});
