---
type: file-note
domain: combat-vtt
path: flutter_app/lib/application/providers/combat_provider.dart
layer: application
language: dart
status: stable
updated: 2027-01-01
tags: [file]
---
# `combat_provider.dart`

> [!abstract] Primary Purpose
> Riverpod `StateNotifier` that owns all live combat state for the active world: the list of `Encounter`s, the active encounter id, an append-capped event log, free-form session notes, AND every battle-map field (token positions/sizes, hidden tokens, fog, annotations, measurements, strokes, vector scene, grid settings). It is the single mutation entrypoint for the combat/VTT tab. Persistence is row-level: it writes ONLY the `combat_state` key inside `world_settings.settings_json` via a debounced patch, never a full world save.

## Inputs / Outputs
**Inputs**
- Providers watched (in the provider factory): `activeCampaignProvider`, `campaignRevisionProvider`, `worldInitialSyncSettledProvider` (all three force notifier rebuild so the `_loaded` gate is re-evaluated on cross-device sync settle).
- Constructor deps (lazy closures): `entityProvider` (entity map), `worldSchemaProvider` (`EncounterConfig`), **`combatCharactersProvider`** (hub chars ∪ `world_characters` mirror), `activeCampaignProvider.notifier.data` (campaign map incl. `combat_state`), `eventBusProvider`, a `saveSettingsPatch` closure, `characterListProvider.notifier.updateInWorld` (HP write-back), and an `_isLoadWithoutDataSafe` gate closure.
- Reads (DAOs / Drift tables): none directly — reads in-memory campaign data map `data['combat_state']`.
- Supabase / CDC subscribed: none directly (goes through campaign provider + pending write buffer).
- Events consumed: none.
- Triggers: constructor calls `_loadFromCampaign()`; provider rebuild on the 3 watched revisions.

**Outputs**
- Public API: `combatProvider` (`StateNotifierProvider<CombatNotifier, CombatState>`). Methods: `createEncounter/switchEncounter/deleteEncounter/renameEncounter`, `addCombatantFromEntity/addCombatantForCharacter/addDirectRow/addAllPlayers/deleteCombatant/clearAll`, `nextTurn/rollInitiatives`, `modifyHp/setStat/addCondition/removeCondition/updateConditionDuration`, `rollHpDice`, `updateSessionNotes/addLog`, `undo/redo`, `saveMapData/toggleTokenHidden/saveFogAndAnnotation/updateGridSettings`, `getSessionState/loadSessionState`.
- Writes (Drift tables): indirectly — patches `world_settings.settings_json['combat_state']`.
- Supabase pushed / RPC: indirectly via `activeCampaignProvider.notifier.saveSettingsPatch` (debounced).
- Events emitted (`EventBus`): `sessionCombatantAdded`, `sessionTurnAdvanced`, `sessionCombatantUpdated` (HP change), each tagged with `campaignId`.

## Dependencies & Links
- Depends on: [[campaign_provider]], [[character_draft]], [[entity]], [[pending_write_buffer]], [[battle_map_snapshot_builder]], [[world_schema]]
- Used by: [[grid_canvas]], [[battlemap_marks_protocol]], [[projection_output]]
- Domain map: [[Combat-and-VTT]]
- System flow: [[Fog-of-War-and-Visibility]]
- Spec / reference: [[SRD-5.2.1]]

## Key Logic / Variables
- **2027-01-01 saved battles:** `saveBattle/loadBattle/deleteBattle/closeBattle/isBattleSaved`, `CombatState.savedBattles` (`domain/entities/saved_battle.dart`, restore rules in `domain/services/saved_battle_restore.dart`, UI `widgets/battle_map/saved_battles.dart`: the empty map's `BattleStartCard`, save dialog, close flow). Stored under its own settings key `saved_battles` (not inside `combat_state`), so the settings patch debounce key now carries the patch keys. Load = new encounter with fresh combatant ids (replaces a blank one); player characters' HP/AC come from the character card. Undo never removes a saved battle. `closeBattle` swaps in a blank encounter; "unsaved" = `battleSignature` matches no saved one. `saveMapData`/`saveFogAndAnnotation`/`updateGridSettings` ignore a removed encounter id (a write in flight can outlive it). `cleanupMapImageRef` keeps a cloud map a saved battle still shows.
- **2026-12-31:** `saveMapImages`; `updateGridSettings` also takes `gridCell`/offsets; `addDirectRow` fills the row's `stats` (hp, max_hp, ac) on D&D too, which the encounter table reads.
- Auto-added player characters are only the active world's (`c.worldId == worldId`, 2026-10-22 `14566544`): a character with no world no longer joins every world's encounter. The session screen's character list filters the same way.
- `_loaded` gate (critical anti-data-loss invariant): write paths (`_saveAndNotify`, `createEncounter`) are no-ops until `_loadFromCampaign` consumes real campaign data OR `_isLoadWithoutDataSafe()` confirms safety (world offline → safe; online + `worldInitialSyncSettledProvider` contains worldId → safe; online + sync pending → defer, stays false). Prevents the session-screen auto-create-encounter post-frame from clobbering cloud `combat_state` with an empty payload during the cross-device pre-sync window.
- `_saveAndNotify` → `_saveSettingsPatch({'combat_state': session})`. The factory routes this through `pendingWriteBufferProvider.schedule(key: 'settings:$worldId:combat_state', kind: WriteKind.combatTick)` — coalesced (timer-reset) read-merge-write; `combatTick` debounce ≈ 500ms. No global `markDirty`, so the old `world_entities` delete+insertAll cycle never fires for combat ticks (F3 row-level).
- Copy numbering (#106): `_pushCombatant` → `_numberDuplicates` names copies of one card `Cultist 1`, `Cultist 2`; the unnumbered first copy is renamed when the second arrives, numbering continues after the highest left; player characters are never numbered. Covers built-in and free paths (not quick-add rows).
- `_eventLogCap = 500`: `_log` trims oldest entries beyond cap.
- `_log` only mutates state — persistence is the caller's job, and every internal caller (`createEncounter`, `nextTurn`, `rollInitiatives`, `modifyHp`, …) follows it with `_saveAndNotify`. The public `addLog` (manual quick-log entries + dice-roll results) did NOT, so those entries lived only in memory: any `activeCampaignProvider.reload()` — LAN sync apply, cloud restore — re-read `combat_state` from Drift and the log snapped back to the last persisted state. `addLog` now calls `_saveAndNotify` itself.
- Combatant snapshot is a deep COPY of source stats — it never reads back from the live entity. Handles both v1 schema (`combat_stats` sub-map) and v2 flat schema (`hp_average`/`ac`/`initiative_modifier`/`initiative_score`). Characters preserve live current HP; non-char entities start at full HP.
- HP/AC write-back: `_syncCharacterFields` mirrors edits onto the source character entity — writes BOTH flat top-level keys (`hp`/`max_hp`/`ac`) AND the nested `combat_stats` sub-map (skipping the nested write caused the card HP to drift behind the header bar).
- **Write-back reaches other players' PCs (fixed 2026-09-13).** Two closures were scoped to the DM's own hub list, so in multiplayer the whole path was a silent no-op: `_characterByEntityId` searched `characterListProvider` (which never holds another player's char — that is why `addCombatantForCharacter` exists at all), and the save closure was `characterListProvider.notifier.update`, which would have forked a hub copy of someone else's PC into the DM's Drift. The source is now `combatCharactersProvider` (the same union the projection snapshot builder uses) and the sink is `updateInWorld`: hub char → `update`, foreign char → `_mirrorPush` only. RLS allows it (`Chars: update` → `owner_id = auth.uid() OR is_world_dm(world_id)`), and the owning player picks the row up through the `world_characters` CDC branch in `world_mirror_applier` (`newOwnerId == selfUid` → `characterListProvider.applyMirror`). Side benefit: `addCombatantFromEntity`'s `isCharacter` detection is now correct for foreign PCs too.
- Initiative: `_rollInitFromSpec` = `1d20 + _evalDiceSpec(spec)`. `_diceSpecRegex` = `([+-])?(\d*)d(\d+)|([+-])?(\d+)` — parses arbitrary mixes like `1d20+3`, `+2+1d6-1`. `rollInitiatives` re-rolls **every** combatant on every call — spec comes from `combat_stats[initiative]` first, then the flat `initiative_modifier` (`_flatInitSpec`); the old "monsters with `initiative_score` are frozen" short-circuit was removed so repeated rolls always produce fresh values. `setStat` on the initiative subfield updates the canonical `c.init` and re-sorts (descending) so a manual table edit shows and reorders immediately. The desktop row and mobile card both display the rolled `c.init` (not the dice spec); the init inline-edit opens empty.
- Initiative "modifier value": new combatants start at the **flat modifier only** — `_flatModValue(spec)` sums only non-dice terms in the spec (ignores `NdM`), so a fresh add shows `+3`/`2`/`0` instead of a `1d20+…` roll (characters from `combat_stats[initiative]`, monsters from `initiative_modifier`). `resetInitModifiers` (new "Reset Initiative" menu item under Roll Initiative, desktop + mobile) restores every combatant to that same flat modifier in one tap. Shared `_initSpecFor(c, entities, cfg)` resolves the spec for both `rollInitiatives` and `resetInitModifiers`.
- HP dice roll: `rollHpDice(combatantId)` is a **pure read** — it resolves the creature's `hp_dice` spec via `_hpDiceSpecFor` (snapshot `hp_dice` copy first, then the source entity's flat `hp_dice`, e.g. `2d8+2`) and returns `_evalDiceSpec(spec)` (null when no spec). The encounter HP editor's roll button calls it to renew max HP (and fill the bar) — the rolled value lands in both the max-HP and HP fields; the editor commits both via `setStat` (max first so the hp clamp never fights the new max). No state is mutated by the roll itself.
- `combatCapableSlugs`: category slugs where `allowedInSections.contains('encounter')`. Characters are always addable regardless of slug.
- `nextTurn`: increments turnIndex, wraps to round+1; on a new round, decrements all condition durations and drops expired ones.
- `getSessionState`: forced JSON round-trip (`jsonDecode(jsonEncode(...))`) because freezed `Encounter.toJson` lacks `explicitToJson` — without it nested `Combatant`/`CombatCondition` stay as object refs and `loadSessionState` crashes.
- `loadSessionState`: legacy heal — rebuilds a minimal `stats` map from typed `hp/maxHp/ac/init` fields when an older save dropped the per-combatant `stats` snapshot.
- Battle-map writes: `saveMapData` (mapPath/token positions/sizes/hiddenTokenIds), `saveFogAndAnnotation` (fogData/annotation/measurements/strokes/`sceneVectorJson` — null leaves unchanged, '' clears), `updateGridSettings` (gridSize/visible/snap/feetPerCell/diagonalRule/showAllHp/hideTokenHud), `toggleTokenHidden` (hidden tokens filtered out of player projection by snapshot builder, ghosted on DM map).

- **Free template (Faz 9, DESIGN §14):** `_encounterConfig` is [[free_encounter]] `encounterConfigOf(schema)` (built-in: unchanged). In a free world `_addCombatant` → `_addFreeCombatant`: the card's block values (`freeCombatantValues`) become the combatant's own `stats` (each Goblin its own HP), the block's card list its starting conditions, `init` the flat part of `freeSortSpec`. `rollInitiatives` evaluates the free spec as the whole roll (V18; no spec keeps the value), `_sortByInitiative` honours `sortDirection: asc` only when free. Write-back goes into the character's block only (`_syncFreeCharacter`: HP, Max HP and a typed number; never the sort value, never the flat built-in keys). Quick-add rows get a `stats` copy. `reorderCombatant(from, to)` — the DM's drag; the turn stays with the combatant who had it.

## Notes
- Combat state lives entirely inside `combat_state` in `world_settings.settings_json` — it does NOT use [[combat_dao]] (that DAO is for a separate normalized encounters/combatants table family that this provider does not touch).
- Related audits: HP "~3 HP" canonical-helper bug fix; eventLog cap 500 perf quick-win (Tier-1 May24).
