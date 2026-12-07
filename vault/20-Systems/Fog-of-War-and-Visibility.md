---
type: system
domain: projection
updated: 2026-12-05
tags: [system]
---

# Fog of War & Visibility

> [!summary] What this is
> The filtering layer that decides what players see vs what the DM sees before content is projected. Hidden tokens, fogged map regions, and entity visibility are resolved here so the projection transport never leaks DM-only data. Owned by [[Projection-Second-Screen]] / [[Combat-and-VTT]].

## Participants
- [[entity_snapshot_builder]] — computes the player-visible entity set.
- [[fog_externalizer]] — serializes fog regions for projection.
- [[battle_map_snapshot_builder]] — assembles the map + tokens snapshot.
- [[battle_map_snapshot]] / [[projection_state]] — the filtered render models.

## Flow
1. DM state (full) lives in [[Combat-and-VTT]] + [[World-and-Content]].
2. On projection update, [[entity_snapshot_builder]] applies visibility rules (hidden flag, fog regions) → player-safe entity list.
3. [[fog_externalizer]] serializes revealed/concealed map regions.
4. [[battle_map_snapshot_builder]] composes map + visible tokens + fog → [[battle_map_snapshot]].
5. Pushed via the chosen [[projection_output]] transport — DM-only fields never cross.

## Key Constants / Invariants
- Filtering happens **before** transport — the player window/screencast/online stream only ever receives the filtered snapshot.
- Hidden flag is end-to-end (DM + player) per the VTT upgrade.
- The player view feathers the fog once per fog change (`blurFog` in `battle_map_projection_view.dart`), never per frame.
- **Deliberate limit — fog hides by drawing, not by withholding** (RAPOR-3 small finding, recorded 2026-12-05). The whole map image and the positions of tokens that are merely under fog (not *hidden*) still reach the player, and the map sits unfogged in the player's media cache; only the painter covers them. Most VTTs work this way and there is no cheap fix (it would mean cutting the map per reveal). Anything that must not reach a player has to be *hidden*, not fogged.

## Related
- MoCs: [[Projection-Second-Screen]], [[Combat-and-VTT]]
- Source Docs: design spec removed after online second-screen shipped (2026-05-22/23).
