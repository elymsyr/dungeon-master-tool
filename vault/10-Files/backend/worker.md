---
type: file-note
domain: backend
path: cloudflare/src/worker.ts
layer: backend
language: typescript
status: stable
updated: 2026-12-03
tags: [file]
---

# `worker.ts`

> [!abstract] Primary Purpose
> The `dmt-assets` Cloudflare Worker — the single HTTP gateway in front of the R2 bucket. It authenticates every asset request with a Supabase JWT, enforces RLS via service-role RPCs, applies per-minute rate limits and per-kind/quota size limits, and streams objects in/out of R2. It also hosts the public first-party content catalog (`/catalog/*`), the world-media **signing** route (`/world-media/sign`, Faz 5d — bytes never pass through the Worker), admin maintenance routes (evict-sweep, full/per-user R2 purge), the newsletter sync/webhook routes and the Patreon routes (`/patreon/userinfo`, `/patreon/webhook` — see [[patreon]]) and the GitHub badge webhook (`/github/webhook` — see [[github]]). The Worker never writes the `community_assets` metadata row — the Flutter client does that.

## Inputs / Outputs
**Inputs**
- Bindings (`Env`): `R2_BUCKET` (R2), three platform rate limiters `CATALOG_RL` / `DL_RL` / `UL_RL` (shared `RateLimiter` interface), `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `ADMIN_TOKEN` (secret), `MAX_UPLOAD_BYTES`; Faz 5d: `R2_BUCKET_NAME` (var) + `R2_ACCOUNT_ID` / `R2_ACCESS_KEY_ID` / `R2_SECRET_ACCESS_KEY` (secret) — S3 API imzası.
- Request headers: `Authorization: Bearer <supabase jwt>`, `X-Asset-Kind`, `X-Content-SHA256`, `Content-Length`, `Content-Type`.
- Calls into `jwt.ts` (`verifyJwt`), `rls.ts` (`checkAssetAccess`, `checkPubUploadAllowed`, `popEvictQueue`, `mediaSignPut`, `mediaSignGet`), `presign.ts` (`presignR2`).
- Indirectly reads Supabase RPCs `get_asset_access`, `get_pub_upload_allowed`, `r2_evict_pop`, `media_sign_put`, `media_sign_get` (all service-role only).

**Outputs**
- R2 object stream (GET), R2 put (PUT), R2 delete (DELETE / purge).
- JSON status responses (`jsonResponse`), `429` rate-limited responses with `Retry-After`.
- Admin endpoints return purge/sweep counts.

## Dependencies & Links
- Depends on: [[worker_jwt]], [[worker_rls]], [[rpc-reference]], [[migrations-media-storage]]
- Used by: [[entity_image_upload]], [[free_media_service]], `beta_purge_with_cleanup` edge fn (kaldırıldı), [[wrangler_config]]
- Domain map: [[Backend-Infra]]
- System flow: [[Media-Storage-Tiers]]
- Spec / reference: [[migrations-security]]

## Key Logic / Variables
- **Routing** (`handleRequest`): `OPTIONS`→CORS 204; `/admin/evict-sweep`, `/admin/purge-user` (admin token **or** self JWT; kimlik gövde ayrıştırılmadan önce); `/world-media/sign` (JWT POST); `/catalog/{key}` (public GET, admin PUT/DELETE); `/assets/{key}` (JWT-gated GET/PUT/DELETE). Key sanitized against `..`, leading `/`, `//`. JWT'yi `authenticate()` çözer (`/assets` ve imza ucu ortak).
- **Auth**: `/assets/*` requires `Bearer` JWT verified by `verifyJwt`; `payload.sub` becomes `userId`. Admin routes use `checkAdminAuth` — `ADMIN_TOKEN` Bearer (rejects if token < 16 chars), async: both sides are SHA-256 hashed and compared with `crypto.subtle.timingSafeEqual`, so neither content nor length leaks through timing (2026-12 denetimi).
- **Download** (`handleDownload`): rate-limit (`DL_RL`, key = userId) → RLS. `pub/...` (pinned marketplace medyası) JWT dışında kapı tutmaz — listing'ler zaten anon taranabiliyor; `worlds/...`, `packages/...` ve `characters/...` bu yoldan **hiç** servis edilmez (403 — imzalı URL'le R2'den). `characters/` 2026-12-03'te eklendi (RAPOR-4 küçük bulgu): `get_asset_access` yalnız `community_assets`'e bakıyor ve oraya herkes istediği anahtarla kendi adına satır ekleyebiliyor; karakter medyasının meşru okuması zaten `/world-media/sign`; all other keys use `checkAssetAccess(userId, r2Key)`. On allow, streams R2 object with `Cache-Control: private, max-age=604800` and `X-Content-SHA256`.
- **Upload** (`handleUpload`): yazılabilir **tek** prefix `pub/{sha}{ext}` (transient 5d'de kalktı; dünya medyası imzalı URL'le doğrudan R2'ye). Başka her key `410 counted_tier_retired` döner (sayılan katman Phase D'den beri emekli; GET hâlâ çalışıyor, eski kopyalar insin diye). `pub/{sha}.{ext}` içerik-adresli olduğu için key'de userId yok; onun yerine (a) key'in sha'sı `X-Content-SHA256` ile birebir eşleşmeli (`400 pub_key_sha_mismatch`, yoksa rezerve edilen sha başka bir key'e yazılabilirdi) ve (b) `checkPubUploadAllowed` ile rezervasyon doğrulanır (`403 pub_not_reserved`). Cap'ler `pub_asset_reserve` RPC'sinde (099'dan beri toplam tavan dünya medyasıyla ortak). Rate-limit (`UL_RL`, key = userId). Size limit = `KIND_MAX_BYTES[X-Asset-Kind] ?? MAX_UPLOAD_BYTES`. Kota kontrolü **yok** — kullanıcı başına kalıcı depolama kotası kaldırıldı; kalan tavanlar havuz tarafında (`transient_reserve`, `pub_asset_reserve`). MIME allowlist: `image/*`, `audio/*`, plus exact `application/gzip`, `application/octet-stream`. `X-Content-SHA256` must be 64 hex chars. Stores `customMetadata`: uploader, sha256, `pinned:'true'`. `put` R2'ye `sha256` seçeneğiyle gider: R2 gövdenin özetini kendisi doğrular, tutmazsa yazmaz (`10037` → `400 sha256_mismatch`). Bu olmadan rezervasyon herhangi bir var olan sha'ya alınabildiği için biri başkasının görselinin üzerine farklı bir dosya yazabiliyordu (2026-12).
- **`KIND_MAX_BYTES`** (yalnız `pub/` PUT'u): portrait/cover = 4 MB; entity/extra/mind-map görselleri = 5 MB; `battle_map` = 10 MB; `world_audio` = 10 MB; `world_pdf` = 20 MB. Must stay in sync with Flutter `MediaKind` — ve dünya medyası için 099'un `world_media_max_bytes`'ı ile aynı sayılar.
- **World-media signing** (`handleWorldMediaSign`, Faz 5d; 5e'den beri paket de): `POST /world-media/sign {op: 'put'|'get', world_id | package_id | character_id, shas}` (5g'den beri karakter de) — JWT → rate limit (put `UL_RL`, get `DL_RL`; **istek başına** bir jeton, 100 sha) → **tek** RPC (`media_sign_put` kapsamın sahibi + rezervasyon, `media_sign_get` dünya üyeliği ya da paket sahipliği + onay) → her satır için `presignR2` (1 sa). PUT'un kapsamı tam olarak biri (`400 invalid_scope`; id `SCOPE_ID_REGEX`); GET kapsam istemez. Key'i SQL döndürüyor (`r2_key`, `media_r2_key`); worker yalnız `worlds/` / `packages/` / `characters/` biçimindeki key'i imzalar (`MEDIA_KEY_REGEX`) — bozuk bir satır `pub/`'a imza aldıramaz. PUT imzası `content-length` + `content-type`'ı bağlar: R2 farklı boyuttaki gövdeyi imza uyuşmazlığıyla reddeder, dosya limiti worker'sız zorlanır. İzni olmayan sha yanıt haritasında yoktur (hata değil). Kimlik bilgisi eksikse `503 presign_not_configured`. `presign.ts` bağımlılıksız SigV4 (WebCrypto HMAC); `npm run check` onu AWS'nin yayımlanmış test vektörüyle doğrular.
- **Catalog** (`handleCatalog`): GET is public, per-IP rate-limited via the **platform `CATALOG_RL` binding** (300/min). 2026-09-21'den beri `dl`/`ul` de aynı yolda — KV sayacı ve `rate_limit.ts` tamamen silindi, bkz. [[wrangler_config]]. `manifest.json` cached 120 s; versioned payloads `public, max-age=31536000, immutable`. PUT/DELETE need `ADMIN_TOKEN`. Objects live under `catalog/` prefix.
- **Delete** (`handleDelete`): `pub/` **reddedilir** (`403 pinned_delete_forbidden`) — pinned objeler paylaşımlı, silimi refcount belirler. Diğerlerinde prefix eşleşmesi.
- **Medya doğrulaması** (129, `src/media_verify.ts`, aynı cron) — `media_verify_batch(200)` doğrulanmamış onaylı satırları + en son doğrulanmış 3 kanaryayı verir; `planMediaVerify` önce kanaryaları `R2_BUCKET.head` ile arar (biri yoksa bağlama yanlış bucket'ta: tur hiçbir şey yazmadan durur, `media_verify_aborted`), sonra var+boyutu tutanı `ok`, olmayanı `bad` sayar; HEAD hatası satırı sonraki tura bırakır. İlk turda (kanarya yok) parti tamamen "yok" ve > 10 ise silme yapılmaz. Sonuç `media_verify_apply(ok, bad)`. Evict sweep'ten ayrı `try`'da. `media_verify.check.mjs`.
- **Cron** (`scheduled()`, `wrangler.toml [triggers]`, 5 dakikada bir — 129'a kadar saatlikti) — 104'ten beri **yedek**: asıl tetik Supabase'in `world_media` silme trigger'ı (`pg_net` → `/admin/evict-sweep`, `SWEEP_TOKEN`). Cron calls the same `sweepEvictQueue(env, 500)` body the HTTP trigger uses. The sweep body was extracted out of the handler precisely so the two share it. Errors are logged (`evict_sweep_cron_failed`) and swallowed — a failed tick just retries next hour.
- **Maintenance**: `handleEvictSweep` (`/admin/evict-sweep`, `ADMIN_TOKEN` **veya** `SWEEP_TOKEN` — ikincisi yalnız bu ucu açar, Supabase Vault'ta da duruyor) pops up to 500 (clamp) rows from `r2_evict_pop` (090/099: bayat satır kuyruktan düşer ama obje hâlâ canlıysa worker'a DÖNMEZ, yani yeniden pinlenmiş / yeniden yüklenmiş obje silinmez), deletes `row.r2_key` — `pub/` refcount düşüşleri ve `worlds/` / `packages/` satır silmeleri. `/admin/purge-all` (tüm bucket'ı silen geliştirme aracı) 2026-12'de kaldırıldı — tek bir sızan token geri dönüşsüz toplu kayıp demekti; sıfırlama gerekirse Dashboard ya da `wrangler r2`. `handleAdminPurgeUser` sweeps the `{userId}/` prefix (UUID rough-validated `[0-9a-fA-F-]{20,64}`); dünya ve paket medyası hesap silinince worlds / user_packages CASCADE → `world_media` → kuyruk yoluyla gider. Auth burada iki kapılı: `ADMIN_TOKEN` **veya** `sub == body.user_id` olan bir kullanıcı JWT'si — hesap silme akışı istemciden çağırdığı için (admin token'ı istemciye inmez), başkasının prefix'i `403 forbidden`. Body önce parse edilir ki JWT'nin `sub`'ı doğrulanacak id ile karşılaştırılabilsin. Çağıran: [[account_deletion_service]].

## Notes
- Worker is the enforcement point for the **pinned** pool and the **permission** gate of world media (bytes of the latter go straight to R2 via presigned URLs); the **free** tier goes directly to Supabase Storage and never touches this Worker (see [[migrations-media-storage]]).
- DB↔R2 consistency on purge is the caller's responsibility; orphan `community_assets`/`free_media_assets` rows must be cleared by migration/RPC first.
- Worker NOT deployed to production per memory notes (catalog initiative deferred).
