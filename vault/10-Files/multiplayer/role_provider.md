---
type: file-note
domain: multiplayer
path: flutter_app/lib/application/providers/role_provider.dart
layer: application
language: dart
status: stable
updated: 2026-12-05
tags: [file]
---

# `role_provider.dart`

> [!abstract] Primary Purpose
> Answers "what am I in this world — DM, player or nothing?" from `world_members`, and decides whether a player membership may act on the local world with that id. The role gates everything online: the world channel subscription, player view (dm-only fields hidden), shared-card wiping, and purge on kick.

## Inputs / Outputs
**Inputs**
- Providers watched: `authProvider`, `appDatabaseProvider` (`WorldsDao`), `activeCampaignIdProvider`.
- Supabase: `world_members` select (`role` for one world; `world_id` of all player rows for the one-time backfill).
- Reads (Drift): `worlds`, side table `player_world_shells`, `migration_progress` row `player_world_shells`.

**Outputs**
- `currentWorldRoleProvider` (active world), `worldRoleProvider(worldId)` (hub, role caches in [[campaign_provider]]), `isPlayerViewProvider`, `worldRoleHintProvider`.
- `fetchOwnWorldRole` — raw server role, throws on error (only `SelfLeaveDetector` in [[world_mirror_applier]]).
- `playerMembershipApplies`, `gatePlayerRole`, `fetchPlayerWorldIds` — the player-shell gate, also used by `online_worlds_provider.dart` and [[world_join_service]].

## Dependencies & Links
- Depends on: [[worlds_dao]] (shell marks)
- Used by: [[world_mirror_applier]], [[campaign_provider]], [[world_join_service]], [[shared_entity_provider]]
- Domain map: [[Multiplayer-and-Online]]
- System flow: [[Share-Broadcast-Flow]]

## Key Logic / Variables
- Errors and "not configured / signed out" → `none` (local mode) in both providers; `fetchOwnWorldRole` alone throws, so "not a member" and "unknown" stay apart.
- **Player-shell gate** (RAPOR-4 #1, 2026-12-05): a world id is client-chosen text. Someone who knows the id of my offline world could open a cloud world with it and make me a player by invite; my local world would then be treated as theirs (unshared cards wiped, purged on kick, my characters pushed to them via `onlineWorldIdsProvider`). A `player` role counts only if the local world does not exist or is marked as a player shell (`WorldsDao.markPlayerShell`, written by [[world_join_service]] `materializeWorld` and by `.dmtz` import of a shell, [[content_codec]]). Otherwise `gatePlayerRole` returns `none` and the world behaves as a plain local world. Shells made before the mark existed are marked once from the server's player memberships (`backfillPlayerShells`, flag in `migration_progress`). `dm` is never gated: only the owner can hold it (128).
- `fetchOwnWorldRole` skips the gate on purpose: it only runs inside a subscribed world, and a gated role never subscribes.
- Server half: migration 130 `world_id_claims` ([[migrations-security]]) stops a new id squat; the gate covers worlds taken offline before 130 and ids leaked through `.dmtz`.

## Notes
- Known limit: a pre-mark shell that had no membership when the backfill ran (kicked while offline, kept locally) is not a shell afterwards; re-joining that world needs the stale copy deleted first.
