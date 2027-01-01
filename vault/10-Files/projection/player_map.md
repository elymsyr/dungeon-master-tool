---
type: file-note
domain: projection
path: flutter_app/lib/application/services/player_map.dart
layer: application
language: dart
status: stable
updated: 2027-01-01
tags: [file]
---

# `player_map.dart`

> [!abstract] Primary Purpose
> The online player's copy of a fogged battle map: background, shown pictures and fog flattened into one JPEG.

## Inputs / Outputs
- `PlayerMapComposer.compose(snapshot)` → local JPEG under `AppPaths.cacheDir/player_maps/` (long edge ≤ 3072, last 4 kept), or null when the background cannot be read.
- `PlayerMapPublisher.apply(state)` → the manifest to send; `onReady` asks for another upsert; `pin` keeps the live copy out of [[world_media_sync]] `prune` (no DB row mentions it).

## Key Logic
- With fog, the manifest carries the composed ref as `mapPath` and no `images`; `fogDataBase64` is still sent, so the player view (and older installed apps) render as before. The fog is baked with the same `blurFog` / `paintFog` as the player view (`battle_map/render/fog_render.dart`).
- Until a new copy is ready the previous copy of the same background is used; with none, `mapPath` is empty. A failed compose/upload is not cached: the next upsert asks again. At least 3 s between builds (upload signing is rate limited).
- Only the online output does this; the second window and screencast are unchanged.

## Links
- Used by: [[projection_output_online]]
- Domain map: [[Projection-Second-Screen]]
- Test: `test/application/services/player_map_test.dart`
