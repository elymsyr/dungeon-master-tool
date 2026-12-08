---
type: file-note
domain: backend
path: cloudflare/src/patreon.ts
layer: backend
language: typescript
status: active
updated: 2026-12-02
tags: [file]
---

# `patreon.ts`

> [!abstract] Primary Purpose
> Patreon destekçi rozetlerini otomatikleştiren worker modülü. İki iş yapar: (1) Supabase'in `custom:patreon` OAuth sağlayıcısına düzleştirilmiş userinfo verir (kullanıcı Patreon'u uygulamada hesabına **bağlayabilsin**), (2) Patreon'un üyelik webhook'unu doğrulayıp tier'ı `patreon_sync_member` RPC'siyle veritabanına yazar. Rozetin hangi DMT kullanıcısına gideceğine SQL karar verir ([[migrations-security]] 120/121).

## Inputs / Outputs
**Inputs**
- `GET /patreon/userinfo` — Supabase'in ilettiği Patreon access token (Bearer). Sır tutmaz.
- `POST /patreon/webhook` — Patreon `members:create|update|delete`; `X-Patreon-Event`, `X-Patreon-Signature` (gövdenin HMAC-MD5'i, `PATREON_WEBHOOK_SECRET`).
- Env: `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `PATREON_WEBHOOK_SECRET`.

**Outputs**
- userinfo: `{ sub, email, name, email_verified }` (Patreon JSON:API düzleştirilmiş).
- webhook: `POST {SUPABASE_URL}/rest/v1/rpc/patreon_sync_member` (service_role) `{ p_patreon_user_id, p_tier, p_email }`. Üyelik dışı event 200 ile yutulur (Patreon yeniden denemesin); kötü imza 401.

## Dependencies & Links
- Depends on: `node-crypto.d.ts` (`node:crypto` tipleri, `nodejs_compat`), [[wrangler_config]]
- Used by: [[worker]] (route dispatch), `cloudflare/patreon-backfill.mjs` (tek seferlik backfill; `memberTier`/`memberEmail`'i yeniden kullanır)
- Domain map: [[Backend-Infra]]
- Spec / reference: [[migrations-security]] (120_patreon_badges, 121_patreon_email_match), [[remote-datasources-index]] (`SupporterBadgesRemoteDataSource`)

## Key Logic / Variables
- **Tier eşleme** (`TIER_RANK`, kampanya `15615504`): Free `28007928` + Base $3 `28675997` → `member`; `30195091` → `mystery`; `30195100` → `ultra`. Birden çok tier'da en yükseği kazanır. `members:delete` ya da bilinen tier yoksa `null` (rozet kalkar). `patron_status`'a bakılmaz: Free üyeler aktif patron sayılmayabilir, `currently_entitled_tiers` belirleyici.
- `memberEmail(body)` — `data.attributes.email` trim + lowercase, boşsa `null`. Webhook payload'ında email olmayabilir; SQL `NULL`'da eskisini korur.
- `verifyPatreonSignature` — `createHmac('md5')` + `timingSafeEqual`. Secret tanımlı değilse webhook 503, kötü JSON 400.
- Rozeti kime vereceği worker'da değil SQL'de: bağlı identity (`auth.identities.provider_id`) önce, yoksa onaylı DMT email'i (`patreon_apply`).
- Kontrol: `npm run check` → `patreon.check.mjs` (tier seçimi, imza, email).
- Backfill: `node --no-warnings --experimental-transform-types patreon-backfill.mjs [--apply]` — kampanya üyelerini sayfalı çeker; varsayılan dry-run. `PATREON_CREATOR_TOKEN`, `--apply` için `SUPABASE_URL` + `SUPABASE_SERVICE_ROLE_KEY`.

## Notes
- 2026-12-02 — İlk sürüm, canlıda. Backfill 15 üyeyi yazdı, 5'i email eşleşmesiyle `member` rozeti aldı; elle verilmiş rozetlere (`source='manual'`) dokunulmaz.
- Uygulama tarafı: Ayarlar → Patreon bölümü (`AuthNotifier.signInWithOAuth(..., link: true)` / `unlinkPatreon()`); admin Badges sekmesi Patreon kaynaklı rozeti etiketler ve değiştirmeden önce uyarır.
