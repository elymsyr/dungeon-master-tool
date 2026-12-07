---
type: file-note
domain: sync
path: flutter_app/lib/application/services/world_mirror_applier.dart
layer: application
language: dart
status: stable
updated: 2026-12-05
tags: [file]
---

# `world_mirror_applier.dart`

> [!abstract] Primary Purpose
> The inbound consumer of the **DM's share channel** — the counterpart to `[[world_mirror_service]]`'s push side. Subscribes to `WorldSyncService.events`, batches them in a 16 ms window, and applies each event to local state. Five tables only: the projection manifest, shared cards (permission only; bodies from `get_shared_entities` since Faz 5.5b), player characters, DM-shared packages, and membership — plus `worlds` meta for delete → trash/purge.

> [!warning] Tam dünya aynası kaldırıldı (2026-08-24)
> Dosya ~1540 satırdan ~900'e indi. `world_entities`, `world_map_data`, `world_sessions`, `world_settings`, `world_mind_map_*` handler'ları ve `applyInitialState`'in tam-dünya çekimi silindi. Paylaşılan kartın gövdesi o gün `entity_shares.payload_json`'dan geliyordu; Faz 5.5b'den beri `get_shared_entities`'ten, 102'den beri oyuncunun Drift'inde (103 sütunu düşürdü). Bkz. [[Share-Broadcast-Flow]].

## Inputs / Outputs
**Inputs**
- Constructor: `Ref ref`, `WorldMirrorService mirror`, `WorldSyncService sync`.
- Subscribed: `sync.events` (`WorldSyncEvent` stream) → `_EventBatcher.add`.
- Reads: `mirror.isEchoOf*` / `isExpectedUnpublish` / `isExpectedCharDelete`, `pendingWriteBufferProvider.isPending`, `authProvider`.
- `applyInitialState(worldId)` pulls `mirror.fetchInitialState` → `(characters, projection)` (oyuncunun kartları ayrı: `_syncShared`, beklenmez); CDC only carries changes made after the subscription, so this seed is load-bearing.

**Outputs**
- Mutates active campaign blob via `activeCampaignProvider.notifier` (captured at construction as `_campaign`, a stable `ActiveCampaignNotifier`).
- Bumps `campaignRevisionProvider` (`_bumpRevision` → triggers UI rebuilds, coalesced per batch).
- Applies to `worldCharactersProvider(worldId)` and `characterListProvider` (`applyMirror`/`removeMirror`/`dropMirror`).
- Writes Drift: `worldMindMapDao` (nodes/edges), `worldPackagesDao`, plus repo persistence (`saveSettingsPatch`, `saveMapData`, `saveSessions`, `saveSession`, `deleteSession`).
- Sets `worldInitialSyncSettledProvider`, `onlineProjectionProvider`, `worldMembersProvider`.
- Schedules `referenceIndexerProvider` reindex, `fetchQueueProvider` prefetch, `evictionSweeperProvider` sweep.

## Dependencies & Links
- Depends on: [[world_meta_sync]], [[world_mirror_service]], [[pending_write_buffer]], [[world_sync_service]], [[package_sync_service]], [[package_import_service]], [[campaign_provider]], `world_characters_provider`, [[projection_state]]
- Used by: world-open wiring (the host provider that watches `currentWorldRoleProvider`), per-user (personal) sync applier (calls `applyCharacterCdc` / `purgeLocalWorld`)
- Domain map: [[Sync-and-Realtime]]
- System flow: [[Share-Broadcast-Flow]]
- Spec / reference: [[migrations-online-worlds]]

## Key Logic / Variables
- **`_EventBatcher`** (window `_kBatchWindow = 16ms`): coalesces idempotent last-writer-wins rows by PK into a `LinkedHashMap` (recency-ordered) — keys: `world_entities/world_sessions/world_characters` by `id`, `world_map_data/world_settings` by `worldId`, `world_packages` by `package_id`. `world_members`/`worlds`/`entity_shares` are NOT coalesced (order matters) → `_ordered` list. On `_fire`, drains coalesced-then-ordered, calls `onFlush`; re-arms a new window if events arrived mid-flush.
- **`_flushBatch`:** applies events sequentially (shared `data` Map — parallel would corrupt), suppresses per-event `_bumpRevision` (`_suppressRevisionBump`), emits one `_doBumpRevision` at window end if `_revisionDirty`.
- **Kimliksiz `world_members` DELETE** (RAPOR-4 #7, 2026-12-03): `oldRecord['user_id']` yoksa (sunucu vekil anahtara geçince) roster `bootstrap(force: true)` ile yeniden çekilir ve `SelfLeaveDetector` (`self_leave_detector.dart`) dünya başına 500 ms birleştirip `fetchOwnWorldRole` ([[role_provider]]; hata fırlatır) ile kendi üyeliğini sunucudan okur. Rol yoksa `_handleSelfLeft` (unpublish echo / DM trash / oyuncu purge — `user_id`'li yoldaki akışın aynısı) dünya başına bir kez; okuma hatası asla "çıkarıldın" sayılmaz. `stop()` dedektörü kapatır.
- **Dispatch `_onEvent`:** first `if (mirror.isEchoOf(e)) return` (self-echo skip), then switch on `e.table` → 12 cases: `world_entities`, `world_characters`, `worlds`, `entity_shares`, `world_members`, `world_map_data`, `world_sessions`, `world_settings`, `world_packages`, `world_projection`, `world_mind_map_nodes`, `world_mind_map_edges`.
- **CDC race guard:** every applier checks `_buffer.isPending(key)` (`entity:$worldId:$id`, `character:$id`, `settings:$worldId:map_data`, `settings:$worldId:$subkey`) and bails if the user has an un-flushed local edit.
- **Entity events:** maintain `data['entities']` map via `_entityRowToBlob` (decodes images/tags/pdfs/attributes columns back to blob). Delete → `referenceIndexer.scheduleRemove` + `evictionSweeper.requestSweep` (30s debounce). Upsert → reindex + `fetchQueue.scheduleAll(refs)` prefetch.
- **Character events (`applyCharacterCdc`):** used by both world and per-user channels. Unchanged-TOAST guard: metadata-only UPDATEs send `payload_json=null` in WAL, so `_resolveFallbackPayload` recovers the existing payload (world row → hub char → never `{}`). Ownership transitions: `world_id==null` → orphan (remove from world view, patch hub to `worldId:null`); `owner_id==self` → full payload into hub char tab; otherwise `dropMirror`. The hub copy's id is always the row's `id` (`_characterFromPayload` `copyWith(id: row.id)`; same at every payload decode site — `_pullCharFromMirror`, claim seed, world/session lists): trusting the payload's `id`, a DM (or a player, through their own row) could overwrite another character of the player, even one in another world (2026-12-05).
- **Member/world DELETE → trash vs purge:** guards in order — `isExpectedUnpublish` (Make Offline, keep local), `_ownsWorldAndLostBeta`/`_ownsAndLostBeta` (involuntary beta loss, preserve), prior role == DM → `_trashLocalWorld` (soft), else recheck role == none → `purgeLocalWorld`. All routed through stable `_campaign` because invalidating `currentWorldRoleProvider` tears down this applier's host.
- **`applyInitialState`:** invalidates shares cache, `_applyWorldMeta(worldId)` (oyuncu tarafı: `mirror.fetchWorldMeta` → `metadata` yaması — DM dünya kapalıyken açıklamayı değiştirdiyse CDC bunu hiç taşımazdı), fetches snapshot; if all 8 buckets empty → mark settled + bump + return; else seed entities/characters/map_data/sessions/settings, `_seedWorldStateJson` (hydrate only keys not already present, skipping `_settingsApplyBlocklist`), `_seedMindMap` (replaceMap per map_id), mark `worldInitialSyncSettledProvider` (sticky — unblocks combat/mind-map write paths).
- **Worlds event (UPDATE/INSERT):** artık yalnız kartın görünen yüzünü taşır — `meta_json` → `decodeWorldMeta` → aktif blob'un `metadata`'sı + `_persistSettingsToDrift` (hub listesi Drift'ten okuyor, dünya kapalı olsa da yazılır). DM'de bail: kendi push'unun echo'su, kapağı yerel yoldan `dmt-public://` ref'e çevirip DM'i kendi dosyasından koparırdı. `state_json` dalı 093 ile düştü (kolon zaten 077'de silinmişti).
- **`world_packages` (player side, 2026-12-05):** local packages are keyed by name and the name is the DM's text. The local name lives on the `world_packages` row: the first event of a share whose name is already a local package gets `freeSharedPackageName` → `Name (2)` (built-in names unchanged); later updates and the DELETE uninstall use the row's name. The DM side keeps the cloud name (the package is theirs). Before this a share named like the player's own package overwrote it, and a kick then purged it with the shell.
- **JSON offload:** `_decodeJsonMaybeOffload` runs `compute()` for payloads >= `_kDecodeOffloadBytes = 4096`.

## Faz 5.5b — kartlar RPC'den (2026-10-02)
- Oyuncunun kartları **yerelde (Drift)**, dünya açılınca depodan geliyor. `_syncShared(worldId)` yalnız doğrular: [[cloud_pull_service]] `syncSharedEntities` damga listesini yerelle karşılaştırıp eksik/değişeni id ile indirir ve yazar (102); dönen satırlar `sharedEntityRowToRaw` ([[entity_share_prepare]]) ile açık dünyanın `data['entities']`'ine de işlenir; damga listesinde olmayan homebrew kart blob'dan düşer (Drift'ten silinen id'ler değil liste esas — açılışın okuması silmeden önce bitmiş olabilir). DM'e hiç yazılmaz (yerel medya yolları): kapı `_isPlayerOf` — dünya açık ve rolü `player` olmalı. Rol `_roleOf`'tan: açık dünyada provider'ın beklediği çözülmüş `currentWorldRoleProvider`, değilse `cachedWorldRole` önbelleği (`worldRoleProvider`). Önbellek çözülmemişse ya da ağ hatası yediyse `none` döner ve DM'i oyuncu sanardı — kırpılmış gövde ya da buluttaki eski dünya kimliği (`_applyWorldMeta`) DM'in Drift'ine yazılırdı; `_isDm` de aynı yoldan. Dünya hâlâ yükleniyorsa (`data == null`) yazılan satırlar `_sharedUninjected`'te bekler — açılışın Drift okuması yazmadan önce bitmiş olabilir; `completeLoad`'un `applyInitialState`'i blob yüklendikten sonra yeniden doğrular ve onları işler.
- Üç tetik: `applyInitialState` (beklenmeden), her `entity_shares` event'i (DELETE dahil), `world_revisions` sinyali (`world_mirror_provider.dart` oyuncuya `onRevision` olarak bağlar). Sinyal ve paylaşım `scheduleSharedRefresh` ile `_kSharedIdle = 1 sn` sessizlikte birleşir; `stop()` zamanlayıcıyı iptal eder.
- `entity_shares` DELETE doğrulamayı tetikler; geri çekilen kart oyuncudan silinir (gri kart 2026-10-02'de kalktı). `payload_json` hiç okunmuyor (`_decodeSharePayload` kalktı).

## Notes
- `_disposed` flag set on `stop()` so in-flight async events bail with a stale ref.
- Shared-package materialization (`_materializeSharedPackageLocally`) re-runs `PackageSyncService.sync` with Tier-0 lookup resolution; retries once on a one-off error.

## Medya (2026-09-08 → Faz 5d, 2026-09-23)
- **Rol DM ise kart doğrulaması tümüyle atlanır** (`_isPlayerOf`). Buluttaki satır `dmt-content://` ref taşıyor; DM'e geri yazmak onun **yerel dosya yollarını ezerdi**.
- Talep-üzerine medya **kalktı (Faz 5d)**: applier artık ne eksik sha bildiriyor (`MissingMediaReporter`) ne de DM tarafında `missing_shas` → `serve` çağırıyor; oturum kapısı (`isSessionOpen`) da gitti. Baytlar multiplayer açılınca zaten dünyanın bulut medyasında ([[world_media_sync]]); oyuncu görseli çizerken [[asset_ref_resolver]] imzalı URL'le çeker. Bkz. [[Media-Storage-Tiers]].
