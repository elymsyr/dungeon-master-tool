---
type: moc
domain: backend
updated: 2026-12-31
tags: [moc]
---

# Backend Infra — Map of Content

> [!summary] Scope
> Server side: Supabase Postgres (79 numbered migrations, RLS policies, RPC functions) + the Cloudflare R2 worker (asset/catalog/admin routes, JWT verify, RLS calls, platform rate limiting). The "Camera Host Services" analogue — everything the client talks to over the network.

## Key Files
- [[worker]] (`cloudflare/src/worker.ts`) — routes: `/assets/*`, `/catalog/*`, `/world-media/sign` (Faz 5d, presigned R2; 5e'den beri paket, 5g'den beri karakter kapsamı da), `/admin/*`, `/newsletter/*`, `/patreon/*`, `/github/webhook`.
- [[patreon]] (`patreon.ts`) — Patreon OAuth userinfo köprüsü + üyelik webhook'u → otomatik destekçi rozeti (migration 120/121).
- [[github]] (`github.ts`) — repo webhook'u (yıldız, fork, completed issue) → GitHub topluluk rozetleri (migration 122/123).
- [[share_links]] (`cloudflare/share`, migration 132 + 134) — paylaşım linki sayfası; yalnız-link snapshot.
- [[worker_jwt]] (`jwt.ts`) — Supabase token verification.
- [[worker_rls]] (`rls.ts`) — RPC calls for access/quota checks.
- [[wrangler_config]] (`wrangler.toml`) — R2 bucket, `[[ratelimits]]` binding'leri, env vars. Tüm rate limiting burada; KV sayacı 2026-09-21'de kaldırıldı.
- [[migrations-auth-social]] — 001–005 backups/assets/social/marketplace.
- [[migrations-online-worlds]] — 026 shared worlds + invites + realtime mirror.
- [[migrations-media-storage]] — 053 free-media bucket, 089 pinned havuzu, **099 dünya medyası** (`world_media`, transient'in sökülmesi), **100 paket medyası** (aynı tabloda `package_id` kapsamı, kapsamlı RPC'ler), **101 karakter medyası** (`character_id` kapsamı, `characters/`), **104 anında R2 temizliği** (`world_media` silinince `pg_net` → worker sweep).
- [[migrations-cloud-mirror]] — 094 satır bazlı bulut aynası, revizyon sinyali, tombstone, oyuncunun tek okuma kapısı.
- [[migrations-security]] — 072/073 RLS hardening + revoke anon execute; 069 bildirimler, **110 bildirim resimleri** (`notification-images` bucket), **111 misafir bildirimleri** (`list_notifications` anon'a açık), **113 güvenlik sertleştirmesi 2** (global EXECUTE varsayılanı + mühür, `profiles` kolon yetkisi, storage tavanı, `world_media` okuması yalnız DM), **127 `profiles_private`** (moderasyon/görülme kolonları client'a kapalı tabloda), **128 güvenlik sertleştirmesi 3** (DM üye ekleyemez; sahiplik devredilemez; `created_at`/`download_count` sunucuda; kısıtlı kullanıcının kalan kapıları; medya kotası rezervasyonu yapana; davet kodu kriptografik), **129 güvenlik sertleştirmesi 4** (kullanıcı başı 500 MB bulut baytı sayacı `cloud_usage`; medya onayı Worker cron'unda R2 HEAD'iyle doğrulanır, havuz yalnız doğrulanmışı sayar; Patreon rozeti yalnız veren hesapça geri alınır; `character_revisions` vekil anahtar), **114 Auth seviyesinde ban** (`banned_users` → `auth.users.banned_until`), **115 denetim kalanları** (`shared-payloads` okuması yalnız yayındaki listing / sahibi / admin, kopya indeksler, FK indeksleri), **119–121 destekçi rozetleri** (admin elle verir; 120'den beri Patreon webhook'u otomatik, 121 email eşleşmesi, 122 çoklu rozet + GitHub, 123 fork rozeti, 124 rozet görünürlüğü, 125 gizli rozet yalnız sahibine/admin'e, admin kimliği kolonları kaldırıldı, 130 bülten abonesine `herald` rozeti).
- [[migrations-moderation]] — **135 şikâyet, engelleme, kelime süzgeci**.
- [[rpc-reference]] — key RPCs: `media_reserve/confirm` (100), `r2_evict_pop`, `get_user_total_storage_used`, `is_admin`, `delete_my_account` (083).
- Hesap silme: `/admin/purge-user` artık admin token'ın yanında **kendi JWT'siyle** de çağrılabilir; akışın tamamı [[account_deletion_service]].

## Data Flow
Client JWT → [[worker]] → [[worker_jwt]] verify → [[worker_rls]] RPC (ownership/quota) → R2 stream. Realtime: DM'in paylaşım kanalı (beş tablo) → client [[world_mirror_applier]] (see [[Share-Broadcast-Flow]]).

## Related Domains
- [[Sync-and-Realtime]] (CDC source) · [[Media-and-Assets]] (storage policy) · [[Multiplayer-and-Online]] (RLS, membership) · [[Deployment-and-Ops]].

## Source Docs
- `supabase/README.md`, `flutter_app/docs/security_media_supabase_r2_audit_may21.md`.
