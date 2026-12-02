---
type: file-note
domain: backend
path: supabase/migrations/072_security_hardening.sql, 073_revoke_anon_execute.sql, 074_lock_internal_helper.sql, 044_beta_exit_world_purge.sql, 063_beta_slot_cap_90.sql, 064_beta_full_reset.sql, 066_beta_access_requests.sql, 069_notifications.sql, 110_notification_images.sql, 111_guest_notifications.sql, 112_promoted_links.sql, 113_security_hardening_2.sql, 114_auth_level_ban.sql, 115_audit_followups.sql, 119_supporter_badges.sql
layer: backend
language: sql
status: stable
updated: 2026-12-01
tags: [file]
---

# `Migrations — Security Hardening, Beta Gates & Broadcast`

> [!abstract] Primary Purpose
> Security/lockdown and beta-program governance. Pins `search_path` on volatile functions, strips `anon` EXECUTE from every `SECURITY DEFINER` RPC (closing Supabase linter findings 0028/0029 and per-uuid info-leak oracles), beta-gates online publishing while keeping JOIN open, manages slot caps / mass wipes / admin-approval request flow, and adds the admin broadcast notification system.

## Inputs / Outputs
**Inputs**
- Run in Supabase SQL Editor. Touch existing RPC grants + `beta_participants`, all `worlds`/`world_characters`/personal-package/asset tables.

**Outputs**
- Grant/attribute changes (072–074), `beta_requests` table (066), `notifications` / `notification_responses` / `notification_reads` (069).
- RPCs: `leave_beta`, `_leave_beta_for`, `request_beta`, `cancel_beta_request`, `admin_*_beta_request`, `admin_create_notification`, `list_notifications`, etc. (see [[rpc-reference]]).

## Dependencies & Links
- Depends on: [[migrations-auth-social]], [[migrations-online-worlds]], [[migrations-media-storage]]
- Used by: `beta_purge_with_cleanup` edge fn (kaldırıldı), `beta_enter_gate.dart` (kaldırıldı), [[heartbeat_service]], [[rpc-reference]]
- Domain map: [[Backend-Infra]]
- System flow: [[Media-Storage-Tiers]]
- Spec / reference: [[Multiplayer-and-Online]]

## Key Logic / Variables — per migration
- **072_security_hardening** — (A) Pins `SET search_path = public, pg_temp` on 10 volatile fns (the `*_cap`/`max_*` constants, `tg_bump_updated_at`, `compact_battlemap_marks`, etc.). (B) Loops `pg_proc` for all `public` `prosecdef=true` fns and `REVOKE EXECUTE ... FROM anon`. Bodies unchanged; admin RPCs already self-guard with `is_admin()` — this is defense-in-depth.
- **073_revoke_anon_execute** — Fixes 072 Part B being a no-op (anon inherits EXECUTE via PUBLIC). Captures current `authenticated`/`service_role` privilege with `has_function_privilege`, `REVOKE EXECUTE ... FROM PUBLIC`, then re-grants the captured roles — so only `anon` is actually closed.
- **074_lock_internal_helper** — (1) Strips all client-role EXECUTE from internal helper `_assert_admin_rate_limit()` (only called from inside other DEFINER fns, where EXECUTE is checked against the function owner). (2) Revokes `anon` EXECUTE on beta oracles `is_beta_active(uuid)` and `get_beta_status()` — both were per-uuid / free-slot info-leak oracles; `authenticated` retained (real users unaffected).
- **044_beta_exit_world_purge** — `leave_beta()` extended to cascade-delete owned worlds + `world_packages`. `publish_world` / `share_package_to_world` beta-gated (only beta-active users create/share online). World JOIN (`redeem_world_invite`, `claim_character`) stays OPEN for non-beta players.
- **063_beta_slot_cap_90** — `beta_slot_cap()` IMMUTABLE → 90 (was 200); `get_beta_status`/`join_beta` read it automatically. No row deletion here.
- **064_beta_full_reset** — One-shot IRREVERSIBLE mass wipe: extracts `leave_beta` body into `_leave_beta_for(uid)` (service_role), then a `DO` block runs it for every `beta_participants` user; clears `campaign-backups` + `free-media` storage objects. No-op on re-run.
- **066_beta_access_requests** — Beta is now admin-approval: `beta_requests` table (PK `user_id`, message ≤500). `_grant_beta_slot(uid)` helper holds slot allocation. `join_beta()` now creates a request (`requested|already|pending|not_signed_in`). `request_beta(msg)` (UPSERT), `cancel_beta_request()`, `admin_list_beta_requests()`, `admin_approve_beta_request`, `admin_reject_beta_request`.
- **069_notifications** — Admin broadcast: `notifications` (title + JSONB blocks: markdown/poll/input), `notification_responses` (one per user, poll/input answers), `notification_reads` (badge tracking). RLS: published → world-readable; writes only via DEFINER RPCs (`admin_create_notification`, `list_notifications`, `submit_notification_response`, `mark_notification_read`, `dismiss_read_notifications`, `admin_notification_responses`, ...). Both tables added to realtime publication.
- **110_notification_images** — Public bucket `notification-images` (10 MB, jpeg/png/webp) for broadcast banners and image blocks (`{id,type:'image',url,path,link?,banner?}` in `notifications.blocks`; tables/RPCs unchanged). Path `{adminUid}/{ms}_{blockId}.{ext}`. INSERT/DELETE only `is_admin()`; SELECT owner-folder **or** `is_admin()` (storage `remove()` needs SELECT, and any admin may delete any notification). Self-check: `supabase/scripts/verify_110.sql`.
- **111_guest_notifications** — `list_notifications()` no longer returns early for a NULL `auth.uid()`: a guest gets published notifications with `my_answers` NULL and `read` false; `GRANT EXECUTE ... TO anon` re-opens just this one RPC after 073's blanket revoke. No anon SELECT on the table (081 kept narrow, `admin_id` not exposed). submit/mark_read/dismiss stay `authenticated`-only. Self-check: `supabase/scripts/verify_111.sql`.
- **112_promoted_links** — Table `promoted_links (label, url, image_url, image_path)` for the support dialog's "Promoted" buttons. SELECT open to `anon` + `authenticated` (explicit GRANT after 081's revoke; no owner column); INSERT/DELETE only `is_admin()`; `url` CHECK `^https?://`. Icon images reuse 110's `notification-images` bucket.
- **113_security_hardening_2** — Güvenlik denetimi 2026-12'nin SQL tarafı. (1) `ALTER DEFAULT PRIVILEGES FOR ROLE postgres REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC` — **global** biçim: 082'nin `IN SCHEMA public` sürümü Postgres'in yerleşik PUBLIC EXECUTE varsayılanını kaldıramıyordu, 082'den sonra yazılan her definer fonksiyon anon'a açık doğdu. Bundan sonra anon'un çağıracağı fonksiyon açık `GRANT ... TO anon` taşır; `public` dışındaki şemada yazılan fonksiyon `authenticated`'a da açıkça GRANT edilir. (2) `pub_asset_release`: NULL `auth.uid()` → `not_signed_in` (42501), yalnız çağıranın ref'leri silinir (eskiden anon herkesin ref'ini düşürüp R2 silimini tetikleyebiliyordu). (3) `profiles`: `authenticated`'ta UPDATE yalnız istemcinin yazdığı 7 kolonda (`user_id, username, display_name, bio, avatar_url, hidden_from_discover, updated_at`), DELETE yok — `online_restricted*` yalnız admin RPC'lerinden. (4) `world_media: scope read` — dünya kapsamını yalnız DM okur (`is_world_dm`). (5) Storage INSERT tavanı, kişinin klasöründe: avatars 10, post-images 1000, free-media 1000; sayımı invoker `my_storage_object_count(bucket)` yapar (politika içinde `storage.objects` alt sorgusu, alt sorgulu bir SELECT politikası eklendiği gün "infinite recursion" verirdi); politikalar artık `TO authenticated`. (6) `listing_downloads (listing_id, user_id)` — `increment_listing_downloads` kişi başı bir kez sayar, eski sayılar korunur. (7) Adına göre değil gövdesine göre silinen 4 ölü `campaign-backups` politikası; `enforce_listing_immutability` / `tg_skip_row` için sabit `search_path`. (8) 082'nin mühür döngüsü yeniden; ardından `list_notifications` anon'a geri, `next_world_revision` / `next_package_revision` / `get_user_total_storage_used` `authenticated`'tan alınır. Self-check: `supabase/scripts/verify_113.sql`.
- **114_auth_level_ban** — `trg_banned_users_auth` (invoker `tg_banned_users_auth`) `banned_users`'ı `auth.users.banned_until`'e yansıtır: ekleme/güncellemede +100 yıl (`infinity` değil — Auth/Go okuyamaz), silmede NULL; mevcut banlar backfill. Auth banlıya giriş ve token yenileme vermez, elde kalan access token ≤ 1 sa. 113'ten ayrı: `auth.users`'a yazma yetkisi yoksa yalnız bu migration düşer; yedek yol Auth Admin API'nin `ban_duration`'ı. Self-check: `supabase/scripts/verify_114.sql`.
- **115_audit_followups** — Denetimin kalanları. (1) `shared-payloads` okuması: sahibi kendi klasörünü, başkası yalnız `marketplace_listings.payload_path`'te hâlâ duran payload'ı, admin hepsini görür (004'ün varsaydığı `shared_items.is_public` kapısı tablo düşünce kalkmıştı, girişli herkes bütün payload'ları — kaldırılmış listing'lerinkiler dahil — listeleyebiliyordu); yeni `shared-payloads admin delete` (admin'in Storage silmesi eskiden sessizce boşa gidiyordu); `idx_ml_payload_path`. (2) Kopya indeksler `idx_profiles_username`, `idx_world_invites_world` düştü. (3) Hesap silmede taranan FK'lere indeks: `world_dice_rolls.user_id`, `notification_reads/dismissals.user_id`, `entity_shares.shared_by/shared_with`, `messages.author_id`, `user_package_entities.owner_id`. (4) `WTurn: dm or owner read` `(SELECT auth.uid())`. Self-check: `supabase/scripts/verify_115.sql`.
- **119_supporter_badges** — `supporter_badges (user_id PK → profiles, tier 'mystery'|'ultra', granted_at, granted_by)`: Patreon destekçi rozeti, kullanıcı başına bir satır. SELECT herkese açık; client yazamaz, tek yazma yolu `admin_set_supporter_badge(p_target, p_tier)` (SECURITY DEFINER, `is_admin()`; `p_tier` NULL rozeti kaldırır) ve her çağrı `admin_audit_log`'a `badge_grant` / `badge_revoke` yazar. FK `profiles`'a, böylece PostgREST `profiles → supporter_badges` embed'i çalışır.

## Notes
- Related but not in this group: 067 (`_purge_beta_user` shared body + `admin_revoke_beta`), 068 (beta quota 100 MB), 070 (14-day inactivity sweep). See [[rpc-reference]].
- Beta exit/purge of R2 + Storage is done by the `beta_purge_with_cleanup` edge fn (kaldırıldı) edge function, which calls these RPCs and then sweeps Storage + the Worker `/admin/purge-user`.
