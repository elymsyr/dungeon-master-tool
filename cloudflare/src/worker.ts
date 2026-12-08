// ============================================================================
// DMT Assets — Cloudflare Worker entry
// ============================================================================
// Endpoint'ler:
//   GET  /assets/{key}       → JWT + RLS + rate limit → R2 stream
//   PUT  /assets/{key}       → JWT + prefix check + MIME allowlist → R2 put
//   POST /world-media/sign   → JWT + tek RPC → N presigned R2 URL (Faz 5d;
//                             5e'den beri paket medyası da)
//   OPTIONS                  → CORS preflight
//
// R2 prefix sınıfları:
//   {userId}/...            → RETIRED counted katmanı. GET çalışır (eski
//                             kopyalar bir sürüm boyunca indirilebilsin),
//                             PUT 410 döner. Bkz. docs/media-storage-redesign.md
//                             "Göç" — sonraki sürümde prefix süpürülecek.
//   worlds/{worldId}/{sha}{ext} → multiplayer dünyanın medyası, dünya yaşadıkça
//                             durur. Baytlar worker'dan GEÇMEZ: istemci
//                             /world-media/sign ile imza alıp R2'ye gider.
//   packages/{packageId}/{sha}{ext} → online paketin medyası (Faz 5e), aynı
//                             yol; yalnız paketin sahibi imza alır.
//   pub/{sha}.{ext}         → pinned marketplace havuzu (içerik-adresli,
//                             dedup'lu, refcount 0 olunca silinir)
//   catalog/...             → first-party içerik, public GET
//
// `worlds/`, `packages/` ve `pub/` tek toplam tavanı paylaşır (099, 9 GB).
//
// Metadata (community_assets tablosu) insert'i Flutter istemcisi yapar;
// Worker DB'ye yazmaz. `pub/` istisnadır: rezervasyonu (pub_asset_reserve)
// client yapar, Worker yalnızca o rezervasyonun varlığını doğrular.
// ============================================================================

import { JwtError, verifyJwt } from './jwt';
import { presignR2, type R2Credentials } from './presign';
import {
  handleNewsletterSync,
  handleResendWebhook,
  type NewsletterEnv,
} from './newsletter';
import { handlePatreonUserinfo, handlePatreonWebhook, type PatreonEnv } from './patreon';
import { handleGithubWebhook, type GithubEnv } from './github';
import {
  checkAssetAccess,
  checkPubUploadAllowed,
  mediaSignGet,
  mediaSignPut,
  mediaVerifyApply,
  mediaVerifyBatch,
  popEvictQueue,
  type MediaScope,
} from './rls';
import { planMediaVerify } from './media_verify';

/// Platform rate limiter binding'i. Sayaç edge'de tutulur — KV write
/// harcamaz, kota dolunca kaybolmaz. Limitler wrangler.toml'da.
interface RateLimiter {
  limit(o: { key: string }): Promise<{ success: boolean }>;
}

export interface Env extends NewsletterEnv, PatreonEnv, GithubEnv {
  R2_BUCKET: R2Bucket;
  CATALOG_RL: RateLimiter; // public /catalog GET, IP başına
  DL_RL: RateLimiter; // /assets GET, kullanıcı başına
  UL_RL: RateLimiter; // /assets PUT, kullanıcı başına
  SUPABASE_URL: string;
  SUPABASE_SERVICE_ROLE_KEY: string;
  MAX_UPLOAD_BYTES: string;
  // wrangler secret put ADMIN_TOKEN — /admin/* + /catalog/* write gate.
  ADMIN_TOKEN?: string;
  // wrangler secret put SWEEP_TOKEN — yalnız /admin/evict-sweep. Supabase
  // Vault'ta da duruyor (104): DB'nin elindeki token bucket'ı silemesin.
  SWEEP_TOKEN?: string;
  // Faz 5d — R2'nin S3 API'si için imza bilgileri. Hesap id'si ve bucket adı
  // [vars]'ta; anahtar çifti `wrangler secret put` ile. Biri eksikse
  // /world-media/sign 503 döner.
  R2_ACCOUNT_ID?: string;
  R2_BUCKET_NAME?: string;
  R2_ACCESS_KEY_ID?: string;
  R2_SECRET_ACCESS_KEY?: string;
}

const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, PUT, POST, DELETE, OPTIONS',
  'Access-Control-Allow-Headers':
    'Authorization, Content-Type, X-Content-SHA256, X-Asset-Kind',
  'Access-Control-Max-Age': '86400',
};

// Per-kind upload limitleri — Flutter MediaKind enum'u ile senkron tutulmalı.
// Bilinmeyen/eksik kind MAX_UPLOAD_BYTES ceiling'ine düşer (eski client uyumu).
// Ücretsiz kind'ler (character_portrait/world_cover/package_cover) normalde
// Worker'a hiç gelmez — Supabase Storage'a gider — ama savunma için listede.
// 429 gövdesinde/başlığında bildirilen sayılar. Platform limiter yalnızca
// { success } döndürüyor, sayaç ya da reset vermiyor — bu yüzden limitler
// wrangler.toml'daki [[ratelimits]] blokları ile elle senkron tutulur.
const CATALOG_LIMIT_PER_MIN = 300;
const DL_LIMIT_PER_MIN = 600;
const UL_LIMIT_PER_MIN = 20;

// Dünya medyasının limiti burada değil: `world_media_reserve` (099) zorlar,
// PUT imzası boyutu bağlar. Bu tablo yalnız `pub/` PUT'u için; sayılar aynı.
const KIND_MAX_BYTES: Record<string, number> = {
  character_portrait: 4 * 1024 * 1024,
  world_cover: 4 * 1024 * 1024,
  package_cover: 4 * 1024 * 1024,
  world_entity_image: 5 * 1024 * 1024,
  package_entity_image: 5 * 1024 * 1024,
  character_extra_image: 5 * 1024 * 1024,
  battle_map: 10 * 1024 * 1024,
  mind_map_image: 5 * 1024 * 1024,
  world_audio: 10 * 1024 * 1024,
  world_pdf: 20 * 1024 * 1024,
};

// Tek imza isteğinde en çok bu kadar sha; istemci partiler hâlinde gelir.
const SIGN_BATCH_MAX = 100;
// İmzalı URL'in ömrü. Üyelikten çıkan biri elindeki URL'i en çok bu kadar
// kullanabilir (belgede bilinçli sınır).
const SIGN_TTL_SEC = 3600;

const ALLOWED_MIME_PREFIXES = ['image/', 'audio/'];
const ALLOWED_MIME_EXACT = new Set<string>([
  'application/gzip',
  'application/octet-stream',
  'application/pdf',
]);

const ASSET_PATH_REGEX = /^\/assets\/(.+)$/;
const CATALOG_PATH_REGEX = /^\/catalog\/(.+)$/;
const SHA256_HEX_REGEX = /^[0-9a-f]{64}$/i;
// Dünya / paket / karakter id'si R2 key'inin parçası — yalnız güvenli karakterler
// (100'ün `_media_scope_owner`'ı aynı kalıba bakıyor).
const SCOPE_ID_REGEX = /^[A-Za-z0-9_-]{1,100}$/;
// Key'i SQL kuruyor; yine de yalnız medya önekleri imzalanır — bozuk bir
// satır `pub/` ya da başka bir öneke imza aldırmasın.
const MEDIA_KEY_REGEX =
  /^(worlds|packages|characters)\/[A-Za-z0-9_-]{1,100}\/[0-9a-f]{64}(\.[a-z0-9]{1,10})?$/;

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    try {
      return await handleRequest(request, env);
    } catch (err) {
      console.error('unhandled_error', err);
      return jsonResponse(500, { error: 'internal_error' });
    }
  },

  // Cron (wrangler.toml [triggers]) — kuyruğu kimse boşaltmazsa R2'da yetim
  // obje birikir ve havuz sayacı gerçeği göstermez. Manuel tetik hâlâ duruyor.
  // Doğrulama ayrı try'da: biri düşerse öteki yine çalışsın.
  async scheduled(_event: ScheduledController, env: Env): Promise<void> {
    try {
      const res = await sweepEvictQueue(env, 500);
      console.log('evict_sweep_cron', res.popped, res.deleted);
    } catch (err) {
      console.error('evict_sweep_cron_failed', err);
    }
    try {
      await sweepMediaVerify(env, 200);
    } catch (err) {
      console.error('media_verify_cron_failed', err);
    }
  },
};

async function handleRequest(request: Request, env: Env): Promise<Response> {
  if (request.method === 'OPTIONS') {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }

  const url = new URL(request.url);

  // Admin / maintenance routes — Bearer ADMIN_TOKEN ile gated.
  if (url.pathname === '/admin/evict-sweep') {
    return handleEvictSweep(request, env);
  }
  if (url.pathname === '/admin/purge-user') {
    return handleAdminPurgeUser(request, env);
  }

  if (url.pathname === '/newsletter/sync') {
    return handleNewsletterSync(request, env);
  }
  if (url.pathname === '/newsletter/webhook') {
    return handleResendWebhook(request, env);
  }

  if (url.pathname === '/patreon/userinfo') {
    return handlePatreonUserinfo(request);
  }
  if (url.pathname === '/patreon/webhook') {
    return handlePatreonWebhook(request, env);
  }
  if (url.pathname === '/github/webhook') {
    return handleGithubWebhook(request, env);
  }

  if (url.pathname === '/world-media/sign') {
    return handleWorldMediaSign(request, env);
  }

  // First-party content catalog — public read, admin-gated write.
  const catalogMatch = url.pathname.match(CATALOG_PATH_REGEX);
  if (catalogMatch) {
    return handleCatalog(request, env, decodeURIComponent(catalogMatch[1]));
  }

  const match = url.pathname.match(ASSET_PATH_REGEX);
  if (!match) {
    return jsonResponse(404, { error: 'route_not_found' });
  }

  const r2Key = decodeURIComponent(match[1]);
  if (r2Key.includes('..') || r2Key.startsWith('/') || r2Key.includes('//')) {
    return jsonResponse(400, { error: 'invalid_key' });
  }

  const userId = await authenticate(request, env);
  if (userId instanceof Response) return userId;

  switch (request.method) {
    case 'GET':
      return handleDownload(env, userId, r2Key);
    case 'PUT':
      return handleUpload(request, env, userId, r2Key);
    case 'DELETE':
      return handleDelete(env, userId, r2Key);
    default:
      return jsonResponse(405, { error: 'method_not_allowed' });
  }
}

async function handleDownload(
  env: Env,
  userId: string,
  r2Key: string,
): Promise<Response> {
  if (!(await env.DL_RL.limit({ key: userId })).success) {
    return rateLimitedResponse(DL_LIMIT_PER_MIN, 60);
  }

  let allowed: boolean;
  try {
    if (r2Key.startsWith('pub/')) {
      // Marketplace medyası herkese açık içeriktir — listing'ler zaten anon
      // taranabiliyor (079). Kapı JWT'nin kendisi; per-obje RLS'i yok.
      allowed = true;
    } else if (
      r2Key.startsWith('worlds/') ||
      r2Key.startsWith('packages/') ||
      r2Key.startsWith('characters/')
    ) {
      // Dünya, paket ve karakter medyası bu yoldan hiç servis edilmez — imzalı
      // URL'le R2'den. Karakterinki de: `get_asset_access` yalnız
      // `community_assets`'e bakıyor, oraya herkes istediği anahtarla kendi
      // adına satır ekleyebiliyor.
      allowed = false;
    } else {
      allowed = await checkAssetAccess(
        env.SUPABASE_URL,
        env.SUPABASE_SERVICE_ROLE_KEY,
        userId,
        r2Key,
      );
    }
  } catch (err) {
    console.error('rls_check_failed', err);
    return jsonResponse(502, { error: 'access_check_failed' });
  }
  if (!allowed) {
    return jsonResponse(403, { error: 'no_access' });
  }

  const object = await env.R2_BUCKET.get(r2Key);
  if (!object) {
    return jsonResponse(404, { error: 'asset_not_found' });
  }

  const headers = new Headers(CORS_HEADERS);
  object.writeHttpMetadata(headers);
  headers.set('etag', object.httpEtag);
  headers.set('Cache-Control', 'private, max-age=604800');
  const sha = object.customMetadata?.sha256;
  if (sha) headers.set('X-Content-SHA256', sha);

  return new Response(object.body, { status: 200, headers });
}

async function handleUpload(
  request: Request,
  env: Env,
  userId: string,
  r2Key: string,
): Promise<Response> {
  // Bu yoldan yazılabilen tek prefix `pub/{sha}.{ext}`. İçerik-adresli olduğu
  // için key'de userId yok — yetkisi rezervasyon kontrolüyle verilir (aşağıda,
  // sha doğrulandıktan sonra). Dünya medyası imzalı URL'le doğrudan R2'ye
  // gider; sayılan katman (`{userId}/...`) emekli, eski kopyaları GET ile
  // inmeye devam eder.
  if (!r2Key.startsWith('pub/')) {
    return jsonResponse(410, { error: 'counted_tier_retired' });
  }

  if (!(await env.UL_RL.limit({ key: userId })).success) {
    return rateLimitedResponse(UL_LIMIT_PER_MIN, 60);
  }

  // Effective limit = per-kind limit; bilinmeyen/eksik kind MAX_UPLOAD_BYTES
  // ceiling'ine düşer (eski client). KIND_MAX_BYTES yetkilidir.
  const ceilingBytes = parseInt(env.MAX_UPLOAD_BYTES, 10);
  const assetKind = request.headers.get('X-Asset-Kind') ?? '';
  const maxBytes = KIND_MAX_BYTES[assetKind] ?? ceilingBytes;
  const contentLength = parseInt(
    request.headers.get('Content-Length') ?? '0',
    10,
  );
  if (!contentLength || contentLength > maxBytes) {
    return jsonResponse(413, {
      error: 'too_large',
      max_bytes: maxBytes,
      kind: assetKind,
    });
  }

  const contentType = (request.headers.get('Content-Type') ?? '').toLowerCase();
  if (!isMimeAllowed(contentType)) {
    return jsonResponse(415, {
      error: 'unsupported_media_type',
      content_type: contentType,
    });
  }

  const sha256 = request.headers.get('X-Content-SHA256');
  if (!sha256 || !SHA256_HEX_REGEX.test(sha256)) {
    return jsonResponse(400, { error: 'missing_or_invalid_sha256' });
  }

  // Key içerik-adresli olmalı: `pub/{sha}.{ext}`. Aksi halde bir kullanıcı
  // rezerve ettiği sha ile başka bir key'e yazabilirdi.
  const pubName = r2Key.slice('pub/'.length);
  const dot = pubName.indexOf('.');
  const pubSha = (dot < 0 ? pubName : pubName.slice(0, dot)).toLowerCase();
  if (pubSha !== sha256.toLowerCase() || pubName.includes('/')) {
    return jsonResponse(400, { error: 'pub_key_sha_mismatch' });
  }
  let reserved: boolean;
  try {
    reserved = await checkPubUploadAllowed(
      env.SUPABASE_URL,
      env.SUPABASE_SERVICE_ROLE_KEY,
      userId,
      pubSha,
    );
  } catch (err) {
    console.error('pub_reserve_check_failed', err);
    return jsonResponse(502, { error: 'pub_reserve_check_failed' });
  }
  if (!reserved) {
    // Cap'ler ve dedup rezervasyon RPC'sinde; buraya rezervasyonsuz gelmek
    // ya eski client ya da kötü niyet demek.
    return jsonResponse(403, { error: 'pub_not_reserved' });
  }

  if (!request.body) {
    return jsonResponse(400, { error: 'empty_body' });
  }

  // R2 gövdenin özetini kendisi doğrular: rezervasyon herhangi bir var olan
  // sha'ya alınabildiği için, kontrol olmadan biri başkasının objesinin
  // üzerine farklı bir dosya yazabilirdi. Tutmazsa R2 yazmaz (10037).
  try {
    await env.R2_BUCKET.put(r2Key, request.body, {
      sha256: pubSha,
      httpMetadata: { contentType },
      customMetadata: {
        uploader: userId,
        sha256: pubSha,
        pinned: 'true',
      },
    });
  } catch (err) {
    if (err instanceof Error && err.message.endsWith('(10037)')) {
      return jsonResponse(400, { error: 'sha256_mismatch' });
    }
    throw err;
  }

  return jsonResponse(200, {
    ok: true,
    key: r2Key,
    sha256: sha256.toLowerCase(),
    size: contentLength,
  });
}

async function handleDelete(
  env: Env,
  userId: string,
  r2Key: string,
): Promise<Response> {
  // `pub/` objeleri paylaşımlıdır — silinmesini refcount belirler
  // (pub_asset_release → evict kuyruğu → sweep). Doğrudan DELETE, başkasının
  // listing'indeki medyayı yok ederdi.
  if (r2Key.startsWith('pub/')) {
    return jsonResponse(403, { error: 'pinned_delete_forbidden' });
  }
  // Dünya / paket medyasının silinmesi de satırın işi (world_media → kuyruk
  // → sweep).
  if (!r2Key.startsWith(`${userId}/`)) {
    return jsonResponse(403, { error: 'prefix_mismatch' });
  }
  await env.R2_BUCKET.delete(r2Key);
  return jsonResponse(200, { ok: true, key: r2Key });
}

// ── First-party content catalog ───────────────────────────────────────────────
// GET    /catalog/{key} → PUBLIC (no JWT). Official content is world-readable.
// PUT    /catalog/{key} → Bearer ADMIN_TOKEN. The publish CLI uploads here.
// DELETE /catalog/{key} → Bearer ADMIN_TOKEN. Retire an old version.
// Objects live under the `catalog/` R2 prefix. Payloads are immutable versioned
// (`catalog/{type}/{slug}@{ver}.json.gz`) so only `manifest.json` is short-cached.
async function handleCatalog(
  request: Request,
  env: Env,
  catalogKey: string,
): Promise<Response> {
  if (
    catalogKey.includes('..') ||
    catalogKey.startsWith('/') ||
    catalogKey.includes('//')
  ) {
    return jsonResponse(400, { error: 'invalid_key' });
  }
  const r2Key = `catalog/${catalogKey}`;

  switch (request.method) {
    case 'GET':
      return handleCatalogGet(request, env, catalogKey, r2Key);
    case 'PUT':
      if (!(await checkAdminAuth(request, env))) {
        return jsonResponse(401, { error: 'admin_auth_required' });
      }
      return handleCatalogPut(request, env, r2Key);
    case 'DELETE':
      if (!(await checkAdminAuth(request, env))) {
        return jsonResponse(401, { error: 'admin_auth_required' });
      }
      await env.R2_BUCKET.delete(r2Key);
      return jsonResponse(200, { ok: true, key: r2Key });
    default:
      return jsonResponse(405, { error: 'method_not_allowed' });
  }
}

async function handleCatalogGet(
  request: Request,
  env: Env,
  catalogKey: string,
  r2Key: string,
): Promise<Response> {
  // Per-IP rate limit — a public endpoint must not be hammerable. Generous:
  // browsing + installing a catalog issues many GETs.
  const ip = request.headers.get('CF-Connecting-IP') ?? 'anon';
  if (!(await env.CATALOG_RL.limit({ key: ip })).success) {
    return rateLimitedResponse(CATALOG_LIMIT_PER_MIN, 60);
  }

  const object = await env.R2_BUCKET.get(r2Key);
  if (!object) {
    return jsonResponse(404, { error: 'catalog_object_not_found' });
  }
  const headers = new Headers(CORS_HEADERS);
  object.writeHttpMetadata(headers);
  headers.set('etag', object.httpEtag);
  // The manifest changes on republish → short TTL; versioned payloads are
  // immutable → cache hard at the edge.
  headers.set(
    'Cache-Control',
    catalogKey === 'manifest.json'
      ? 'public, max-age=120'
      : 'public, max-age=31536000, immutable',
  );
  return new Response(object.body, { status: 200, headers });
}

async function handleCatalogPut(
  request: Request,
  env: Env,
  r2Key: string,
): Promise<Response> {
  if (!request.body) {
    return jsonResponse(400, { error: 'empty_body' });
  }
  const contentType =
    request.headers.get('Content-Type') ?? 'application/octet-stream';
  await env.R2_BUCKET.put(r2Key, request.body, {
    httpMetadata: { contentType },
    customMetadata: { catalog: 'true' },
  });
  return jsonResponse(200, { ok: true, key: r2Key });
}

// ── Admin gate ───────────────────────────────────────────────────────────────
// ADMIN_TOKEN secret yoksa endpoint kapalı. Token Bearer ile gelir.
// Karşılaştırma sabit zamanlı: iki tarafın da özeti alınır, böylece ne içerik
// ne uzunluk zamanlamadan sızar.
async function checkAdminAuth(
  request: Request,
  env: Env,
  expected = env.ADMIN_TOKEN,
): Promise<boolean> {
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

// /admin/evict-sweep — r2_evict_queue'dan N satır al, R2'da sil. Kuyruğa
// refcount'u sıfırlanan `pub/` objeleri ve satırı silinen dünya medyası
// (`worlds/`) düşer. 104'ten beri `world_media` silinince Supabase (pg_net)
// SWEEP_TOKEN ile çağırıyor; saatlik cron yedek, ADMIN_TOKEN elle tetik.
async function handleEvictSweep(
  request: Request,
  env: Env,
): Promise<Response> {
  if (request.method !== 'POST') {
    return jsonResponse(405, { error: 'method_not_allowed' });
  }
  if (
    !(await checkAdminAuth(request, env)) &&
    !(await checkAdminAuth(request, env, env.SWEEP_TOKEN))
  ) {
    return jsonResponse(401, { error: 'admin_auth_required' });
  }
  const limitParam = new URL(request.url).searchParams.get('limit');
  const limit = Math.min(
    Math.max(parseInt(limitParam ?? '50', 10) || 50, 1),
    500,
  );
  try {
    const res = await sweepEvictQueue(env, limit);
    return jsonResponse(200, { ok: true, ...res });
  } catch (err) {
    console.error('evict_pop_failed', err);
    return jsonResponse(502, { error: 'evict_pop_failed' });
  }
}

// Kuyruktan `limit` satır al, R2'da sil. HTTP tetik ve cron ortak kullanır.
async function sweepEvictQueue(
  env: Env,
  limit: number,
): Promise<{ popped: number; deleted: number }> {
  const popped = await popEvictQueue(
    env.SUPABASE_URL,
    env.SUPABASE_SERVICE_ROLE_KEY,
    limit,
  );
  let deleted = 0;
  for (const row of popped) {
    const key = row.r2_key;
    try {
      await env.R2_BUCKET.delete(key);
      deleted++;
    } catch (err) {
      console.error('evict_r2_delete_failed', key, err);
    }
  }
  return { popped: popped.length, deleted };
}

// Onaylanmış ama doğrulanmamış medyayı R2'de HEAD'le (129). Tutan satır
// verified_at alır, nesnesi olmayan silinir (tahliye kuyruğu trigger'la
// beslenir). Kanarya yoksa ya da ilk turda her şey "yok" ise hiçbir şey yazılmaz.
async function sweepMediaVerify(env: Env, limit: number): Promise<void> {
  const rows = await mediaVerifyBatch(
    env.SUPABASE_URL,
    env.SUPABASE_SERVICE_ROLE_KEY,
    limit,
  );
  if (!rows.some((r) => !r.canary)) return;
  const plan = await planMediaVerify(rows, (key) => env.R2_BUCKET.head(key));
  if (plan.abort) {
    console.error('media_verify_aborted', plan.abort);
    return;
  }
  if (plan.ok.length === 0 && plan.bad.length === 0) return;
  const res = await mediaVerifyApply(
    env.SUPABASE_URL,
    env.SUPABASE_SERVICE_ROLE_KEY,
    plan.ok,
    plan.bad,
  );
  console.log('media_verify_cron', res.verified, res.removed);
}

// /admin/purge-user — kullanıcının kullanıcı-prefix'li R2 objelerini siler.
// Hesap silme / admin moderasyon akışında çağrılır. Yalnız emekli sayılan
// katmanın `{userId}/...` prefix'i: dünya ve paket medyası (`worlds/`,
// `packages/`) hesap silinince worlds / user_packages CASCADE → world_media →
// kuyruk yoluyla zaten gidiyor.
// Cursor-paginated R2 list + batch delete, prefix-scoped.
// Body: { "user_id": "<uuid>" }. Auth: Bearer ADMIN_TOKEN — VEYA sub'ı
// `user_id`'ye eşit bir kullanıcı JWT'si (self-service hesap silme; kullanıcı
// yalnızca kendi prefix'ini silebilir, admin token'ı istemciye inmez).
async function handleAdminPurgeUser(
  request: Request,
  env: Env,
): Promise<Response> {
  if (request.method !== 'POST') {
    return jsonResponse(405, { error: 'method_not_allowed' });
  }
  // Kimlik önce: girişsiz biri gövdeyi ayrıştırtamasın.
  const isAdmin = await checkAdminAuth(request, env);
  let sub: string | null = null;
  if (!isAdmin) {
    const authHeader = request.headers.get('Authorization') ?? '';
    if (!authHeader.startsWith('Bearer ')) {
      return jsonResponse(401, { error: 'missing_token' });
    }
    try {
      sub = (await verifyJwt(authHeader.slice(7), env.SUPABASE_URL)).sub;
    } catch (err) {
      const reason = err instanceof JwtError ? err.reason : 'invalid_token';
      return jsonResponse(401, { error: reason });
    }
  }
  let body: { user_id?: unknown };
  try {
    body = (await request.json()) as { user_id?: unknown };
  } catch (_) {
    return jsonResponse(400, { error: 'invalid_json' });
  }
  const userId = typeof body.user_id === 'string' ? body.user_id.trim() : '';
  // UUID rough validation — path traversal & accidental wildcard guard.
  if (!/^[0-9a-fA-F-]{20,64}$/.test(userId)) {
    return jsonResponse(400, { error: 'invalid_user_id' });
  }
  if (!isAdmin && sub !== userId) {
    return jsonResponse(403, { error: 'forbidden' });
  }
  const dry = new URL(request.url).searchParams.get('dry') === '1';

  const prefixes = [`${userId}/`];
  let totalListed = 0;
  let totalDeleted = 0;
  const batchSize = 200;

  for (const prefix of prefixes) {
    let cursor: string | undefined;
    // Aynı invocation içinde sayfalama — büyük kullanıcılar için worker
    // 30sn limiti. Tek user için tipik <100 obje, ama yine de cursor
    // pattern korunur — admin endpoint'i ihtiyaç olursa retry edebilir.
    do {
      const listed = await env.R2_BUCKET.list({
        prefix,
        cursor,
        limit: 1000,
      });
      totalListed += listed.objects.length;
      if (!dry && listed.objects.length > 0) {
        for (let i = 0; i < listed.objects.length; i += batchSize) {
          const slice = listed.objects.slice(i, i + batchSize);
          await Promise.all(
            slice.map((o) =>
              env.R2_BUCKET.delete(o.key)
                .then(() => {
                  totalDeleted++;
                })
                .catch((err) =>
                  console.error('purge_user_delete_failed', o.key, err),
                ),
            ),
          );
        }
      }
      cursor = listed.truncated ? listed.cursor : undefined;
    } while (cursor);
  }

  return jsonResponse(200, {
    ok: true,
    user_id: userId,
    listed: totalListed,
    deleted: dry ? 0 : totalDeleted,
    dry,
  });
}

// POST /world-media/sign {op: 'put', world_id | package_id | character_id, shas}
//                       | {op: 'get', shas}
// → {urls: {sha: url}, expires_in}. İzin TEK RPC ile, N sha birden; bayt
// worker'dan geçmez. İzni olmayan sha haritada yoktur (hata değil). PUT'un
// kapsamı tam olarak biri; GET kapsam istemez (ref yalnız sha taşıyor).
async function handleWorldMediaSign(
  request: Request,
  env: Env,
): Promise<Response> {
  if (request.method !== 'POST') {
    return jsonResponse(405, { error: 'method_not_allowed' });
  }
  const userId = await authenticate(request, env);
  if (userId instanceof Response) return userId;

  const creds = r2Credentials(env);
  if (!creds) {
    return jsonResponse(503, { error: 'presign_not_configured' });
  }

  let body: {
    op?: unknown;
    world_id?: unknown;
    package_id?: unknown;
    character_id?: unknown;
    shas?: unknown;
  };
  try {
    body = (await request.json()) as typeof body;
  } catch (_) {
    return jsonResponse(400, { error: 'invalid_json' });
  }
  const shas = Array.isArray(body.shas)
    ? [
        ...new Set(
          body.shas
            .filter((s): s is string => typeof s === 'string')
            .map((s) => s.toLowerCase()),
        ),
      ]
    : [];
  if (
    shas.length === 0 ||
    shas.length > SIGN_BATCH_MAX ||
    !shas.every((s) => SHA256_HEX_REGEX.test(s))
  ) {
    return jsonResponse(400, { error: 'invalid_shas', max: SIGN_BATCH_MAX });
  }

  const urls: Record<string, string> = {};
  try {
    if (body.op === 'put') {
      if (!(await env.UL_RL.limit({ key: userId })).success) {
        return rateLimitedResponse(UL_LIMIT_PER_MIN, 60);
      }
      const ids: [MediaScope, string][] = (
        [
          ['world', body.world_id],
          ['package', body.package_id],
          ['character', body.character_id],
        ] as [MediaScope, unknown][]
      ).filter((e): e is [MediaScope, string] => typeof e[1] === 'string' && e[1] !== '');
      if (ids.length !== 1 || !SCOPE_ID_REGEX.test(ids[0][1])) {
        return jsonResponse(400, { error: 'invalid_scope' });
      }
      const [scope, scopeId] = ids[0];
      const rows = await mediaSignPut(
        env.SUPABASE_URL,
        env.SUPABASE_SERVICE_ROLE_KEY,
        userId,
        scope,
        scopeId,
        shas,
      );
      for (const r of rows) {
        if (!MEDIA_KEY_REGEX.test(r.r2_key)) continue;
        urls[r.sha256] = await presignR2(
          creds,
          'PUT',
          r.r2_key,
          SIGN_TTL_SEC,
          { 'content-length': String(r.bytes), 'content-type': r.mime },
        );
      }
    } else if (body.op === 'get') {
      if (!(await env.DL_RL.limit({ key: userId })).success) {
        return rateLimitedResponse(DL_LIMIT_PER_MIN, 60);
      }
      const rows = await mediaSignGet(
        env.SUPABASE_URL,
        env.SUPABASE_SERVICE_ROLE_KEY,
        userId,
        shas,
      );
      for (const r of rows) {
        if (!MEDIA_KEY_REGEX.test(r.r2_key)) continue;
        urls[r.sha256] = await presignR2(creds, 'GET', r.r2_key, SIGN_TTL_SEC);
      }
    } else {
      return jsonResponse(400, { error: 'invalid_op' });
    }
  } catch (err) {
    console.error('world_media_sign_failed', err);
    return jsonResponse(502, { error: 'sign_check_failed' });
  }
  return jsonResponse(200, { urls, expires_in: SIGN_TTL_SEC });
}

function r2Credentials(env: Env): R2Credentials | null {
  const { R2_ACCOUNT_ID, R2_BUCKET_NAME, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY } =
    env;
  if (!R2_ACCOUNT_ID || !R2_BUCKET_NAME || !R2_ACCESS_KEY_ID || !R2_SECRET_ACCESS_KEY) {
    return null;
  }
  return {
    accountId: R2_ACCOUNT_ID,
    bucket: R2_BUCKET_NAME,
    accessKeyId: R2_ACCESS_KEY_ID,
    secretAccessKey: R2_SECRET_ACCESS_KEY,
  };
}

/// `Authorization: Bearer <supabase jwt>` → kullanıcı id'si, ya da 401.
async function authenticate(
  request: Request,
  env: Env,
): Promise<string | Response> {
  const authHeader = request.headers.get('Authorization') ?? '';
  if (!authHeader.startsWith('Bearer ')) {
    return jsonResponse(401, { error: 'missing_token' });
  }
  try {
    const payload = await verifyJwt(authHeader.slice(7), env.SUPABASE_URL);
    return payload.sub;
  } catch (err) {
    const reason = err instanceof JwtError ? err.reason : 'invalid_token';
    return jsonResponse(401, { error: reason });
  }
}

function isMimeAllowed(mime: string): boolean {
  if (ALLOWED_MIME_EXACT.has(mime)) return true;
  return ALLOWED_MIME_PREFIXES.some((p) => mime.startsWith(p));
}

function rateLimitedResponse(limit: number, resetSeconds: number): Response {
  const headers = new Headers(CORS_HEADERS);
  headers.set('Content-Type', 'application/json');
  headers.set('Retry-After', String(resetSeconds));
  headers.set('X-RateLimit-Limit', String(limit));
  return new Response(
    JSON.stringify({
      error: 'rate_limited',
      limit,
      retry_after: resetSeconds,
    }),
    { status: 429, headers },
  );
}

function jsonResponse(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      'Content-Type': 'application/json',
    },
  });
}
