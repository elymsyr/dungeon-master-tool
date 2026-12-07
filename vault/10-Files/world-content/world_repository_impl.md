---
type: file-note
domain: world-content
path: flutter_app/lib/data/repositories/world_repository_impl.dart
layer: data
language: dart
status: stable
updated: 2026-12-05
tags: [file]
---

# `world_repository_impl.dart`

> [!abstract] Primary Purpose
> The v12 Drift-backed implementation of `CampaignRepository`. Translates the legacy `Map<String,dynamic>` world blob into normalized rows across `worlds`, `world_entities`, `world_settings`, `world_map_data`, `world_sessions`, and back. Handles create (with built-in SRD bootstrap), load (with built-in synthesis + schema overlay), row-level + bulk save, trash/restore, and the full cascade purge.

> [!important] Kimlik `worldId` (Faz 2.5, 2026-09-21)
> **Her metot artık dünya id'si alıyor, isim değil.** `worldName` salt etiket: değişebilir, benzersiz değil, hiçbir şeyi anahtarlamaz. `_findByName` kalktı — her arama `worldsDao.getById`. `create` artık **yeni id'yi** döndürüyor, `copy` `sourceId` alıyor ve kopyanın id'sini döndürüyor, `renameWorld(worldId, newName)` tek UPDATE. `restoreFromTrash` `trash.sourceId` (= dünyanın id'si) ile geri yüklüyor ve aynı id yaşıyorsa bayat trash satırını sessizce düşürüyor.

## Inputs / Outputs
**Inputs**
- Constructor deps: `AppDatabase _db`.
- Reads (DAOs): `worldsDao`, `worldSettingsDao`, `worldEntitiesDao`, `worldMapDataDao`, `worldSessionsDao`, `installedPackagesDao`, `trashDao`, `packagesDao` (purge), plus `entitySharesDao`, `worldMembersDao`, `worldInvitesDao`, `worldPackagesDao`, `mapPinsDao`, `timelinePinsDao` (purge cascade).
- Built-in bootstrap: `SrdCorePackageBootstrap`, `SrdCoreBootstrap`, `generateBuiltinDnd5eV2Schema()`, `synthesizeWorldBuiltins`.

**Outputs**
- Public API: implements `CampaignRepository` — `listWorlds` (`(id, name)` çiftleri; eski `getAvailable` isim listesi kalktı), `load`, `create`, `save`, `saveEntity`, `deleteEntity`, `saveSettingsPatch`, `saveMapData`, `saveSessions`/`saveSession`/`deleteSession`, `delete`, `purge`, `restoreFromTrash`, `permanentlyDelete`, `copy`, `claimIds`, `renameWorld`, `installedPackages`. **Hepsi `worldId` ile anahtarlı.**
- Writes (Drift): `worlds`, `world_settings`, `world_entities`, `world_map_data`, `world_sessions`, `trash_items` (+ cascade deletes across membership/share/pin/package-link tables on purge).

## Dependencies & Links
- Depends on: [[worlds_dao]], [[world_entities_dao]], [[packages_dao]], [[world_schema]], [[srd_core_pack]], [[tables-worlds]], [[drift_database]]
- Used by: [[campaign_provider]] (via `campaignRepositoryProvider`)
- Domain map: [[World-and-Content]]
- System flow:
- Spec / reference: [[Data-Layer]]

## Key Logic / Variables
- **Rename klasörü `LocalMediaLocalizer.worldDir` ile bulur.** Ham adla kurulan yol, adında Windows'ta yasak karakter olan dünyalarda medya klasörüyle eşleşmiyordu.
- **Storage split** (PR-D3 v12): `worlds` row = id/name/template_*/timestamps. `world_entities` rows = entities. Everything else dynamic (combat_state, mind_maps, map_view, ...) packed into `world_settings.settings_json`. Schema content rides in `settings_json` under key `_world_schema` (`_schemaSettingsKey`) — the legacy `world_schemas` table is gone.
- **`_typedTopKeys`**: `world_id, world_name, created_at, entities, world_schema, template_id, template_hash, template_original_hash` — excluded from the settings blob.
- **`_findByName`** uses indexed `worldsDao.getByName` (SS-1/DB-3 — replaced `getAll()` + linear scan on every debounced write; 12 call sites).
- **`loadSchema(worldId)`** (2026-12-03): yalnız `world_schema` — `load`'un döndürdüğünün aynısı, kart satırı okumadan ve synth/SRD self-heal'i koşmadan. İki yol tek yardımcıyı (`_worldSchemaMap`) paylaşır: anlık görüntü varsa built-in şablonda `_overlayMissingBuiltinCategories`, yoksa v2 built-in. Dünya yoksa null. Çağıran [[cloud_push_provider]]: açık olmayan dünyanın bulut push'u sır listesini (`dm_only_keys`) buradan hesaplıyor (RAPOR-2 #1). Paket ekranının adaptörü (`_PackageAsCampaignRepo`) bellekteki `world_schema`'yı döner.
- **`load` (`_loadFromDb`)**: decodes settings blob, pops `_world_schema`, joins `world_entities` rows into an entities map (tracking `package_entity_id` coverage), then **self-heals** built-in worlds (re-links SRD pack + re-imports) — unless the world carries `_srdCoreOptOut: true` and runs `synthesizeWorldBuiltins` (F1 — built-in pack rows live once in `package_entities`, synthesized per-world rather than duplicated). The synth's CPU part (v5 ids, JSON decode, ref remap) runs in a `compute` isolate, and the pack rows are kept in memory keyed by package id + `updatedAt` (only `SrdCorePackageBootstrap` rewrites them), so a world open no longer blocks the UI isolate for the whole load. The self-heal also runs for an SRD-copy world (snapshot `freeRootId == builtinDnd5eV2SchemaId`, read off the raw map). Built-in schema snapshots (template id = built-in only, so **never a free template's world**: a category the user deleted must stay deleted) are passed through `_overlayMissingBuiltinCategories` so older worlds pick up newly-added built-in categories (e.g. `subspecies`) without a per-world migration; custom categories preserved. Granular `world_map_data` + `world_sessions` rows OVERRIDE anything leaked into the settings blob (reopen-survives-force-close fix).
- **`create`**: requires a template (throws otherwise); computes `currentHash`/`originalHash`; writes `worlds` + schema snapshot; if `includeSrd` (default true) and the template is the built-in one **or an SRD copy** (`isSrdLineage`, free template V28; an empty free template gets nothing) runs `SrdCorePackageBootstrap.ensureInstalled` + `SrdCoreBootstrap.ensureImported`. `includeSrd: false` (the create-world dialog's checkbox) skips the bootstrap and stamps `_srdCoreOptOut: true` into the settings blob so `load`'s self-heal stays off too.
- **`save` yalnız farkı yazar (2026-12-05, RAPOR-2 #5).** Kartlar, oturumlar, harita ve ayar blob'u: değişmeyen satır yazılmaz, damgası ve tombstone'u olmaz (`old.copyWithCompanion(c) == old`, harita/blob için bayt eşitliği); gelmeyen kart/oturum `deleteByIds`/`deleteById` ile silinir. Eskiden `deleteByWorld` + `upsertAll` her karta tombstone + "şimdi" basıyordu, push hepsini `_resurrected` sayıp gönderiyordu: şablon istemi (güncelle/yok say/sustur), `.dmtz` birleştirmesi ya da katalog yeniden kurulumu öbür cihazdaki daha yeni düzenlemeyi LWW'de eziyordu. Test: `world_entity_stamp_test`.
- **`save` (`_saveToDb`)**: bulk path — full-replace `world_entities` ONLY when payload contains the `entities` key (PR-B5 beta-enter wipe defense: a metadata-only payload must NOT wipe rows). Same key-presence rule for `map_data` (upsert into `world_map_data`) and `sessions` (full-replace `world_sessions`: rows absent from the incoming list are deleted). **These granular writes are mandatory, not a nicety** — `_loadFromDb` PREFERS those rows over the settings blob, so writing only the blob left incoming map/sessions silently shadowed on any target that already had rows; LAN sync and cloud restore both looked like "the map never arrived". Entries flagged `synthFlagKey` (built-in synth) are never persisted. `_touchWorld` is UPDATE-only (INSERT path needs NOT-NULL worldName).
- **`saveEntity` değişmeyen kartı yazmaz** (`old.copyWithCompanion(entity) == old` → erken dönüş, `_touchWorld` de yok). [[world_entities_dao]] upsert'ü artık satırı şimdiyle damgalıyor; aynı içerikli bir flush (kartın dispose-flush'ı) aksi halde satırı buluta boşuna gönderir ve öbür DM cihazında pull + `reload()` tetiklerdi — `saveSettingsPatch`'in bayt eşitliği kuralının kart eşi.
- **`saveSessions`** strips typed columns (id/name/is_active/sort_order) from the inner blob and writes them to dedicated `world_sessions` columns.
- **`_purgeWorld`** (cascade): captures package links first, deletes entities/settings/map_data/sessions/installed-packages, then drops any materialized package whose only home was this world (skips `srdCorePackageName`; survives if `countWorldsForPackage > 0`), then clears shares/members/invites/world-packages/map-pins/timeline-pins, finally the `worlds` row.
- **`renameWorld` tek UPDATE.** Eskiden medya klasörünü de taşıyordu ama gövdedeki **mutlak** yolları olduğu gibi bırakıyordu — yani yeniden adlandırılan her dünyanın resimleri kırılıyordu. Klasör artık `worldDir(worldId)` ile anahtarlı, taşınacak bir şey yok.
- **`copy` her satıra yeni id verir** (2026-10-09). Kaynak id'leriyle yazmak kaynağı boşaltıyordu: `world_entities` / `world_sessions` PK'sı yalnız `{id}`, upsert satırı kopyaya *taşıyordu*. Şimdi `copy` = `claimIds(newId, kaynak)` + `LocalMediaLocalizer.copyWorldFiles` (kaynağın klasörünün tamamı — resim, PDF, ek, markdown resmi — kopyalanır, yollar çevrilir) + `localizeWorldPayload` (klasör dışındaki ham resimler) + `installed_packages` bağlantıları. Test: `test/data/repositories/world_copy_test.dart`.
- **`claimIds(worldId, data, {rekey})`** — `rekey` (2026-12-05, RAPOR-2 #2): herkeste aynı olan id'ler (katalog dünyasının kartları ve PC'leri, marketplace indirmesinin kartları ve oturumları) çakışmasa da bu dünyaya bağlanır: `uuid.v5(Namespace.url, '$worldId/$eski')`. Bulutta `world_entities`/`world_sessions`/`world_characters` id'si tek başına birincil anahtar; ikinci kullanıcının satırı ilkininkine çarpıp RLS'ten dönüyordu. Deterministik: aynı dünyaya yeniden kurulum aynı id'yi bulur. Synth fork kuralı önce gelir (fork yeni dünyanın synth id'sine geçer). Payload'da olmayan bir `rekey` id'si (PC) de haritaya girer, bahsetmeleri çevrilsin diye.
- **`claimIds(worldId, data)`** (2026-10-09) — başka yerden gelen içerikle yeni dünya açan her yol `save`'den önce çağırır (copy, marketplace indirme, katalog kurulumu). [[world_entities_dao]] / `WorldSessionsDao`'nun `ownersOutside(worldId)` sorgusuyla **başka dünyada duran** kart ve oturum id'lerini bulur, onlara v4 verir; payload'ın kendi `world_id`'si bu dünyanınkine, yerleşik SRD id'leri (synth ya da synth id'sindeki fork, `synthBuiltinEntityId(world_id, packageEntityId)`) bu dünyanın synth id'sine geçer. Hepsi `remapIdsJson` (`core/utils/deep_copy.dart`) ile ağacın tamamında çevrilir — location_id, attribute ref'leri, oturum/combat, `map_data`, mind map ve metindeki `@[Ad](entity:<id>)` bahsetmeleri. Synth satırlar atılır; `entities` anahtarı yoksa eklenmez (metadata-only save korunur). Çakışma yoksa payload aynen döner — isimle eşleşen yeniden kurulum kendi id'lerini korur. Dönüşteki `ids` (eski → yeni) katalog kurulumunda PC'lere de uygulanır.
- `_builtinCategoryJsonCache` caches the generated built-in category JSON (generator is deterministic except timestamps).

## Notes
- Free template worlds: `test/data/repositories/world_free_template_test.dart`.
- PR-D5 intended to split map_data/sessions/mind_maps to typed tables for granular CDC — map_data + sessions done; mind_maps still in the blob.
