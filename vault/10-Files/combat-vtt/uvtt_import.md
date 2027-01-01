---
type: file-note
domain: combat-vtt
path: flutter_app/lib/application/services/uvtt_import.dart
layer: application
language: dart
status: active
updated: 2027-01-01
tags: [file]
---

# `uvtt_import.dart`

> [!abstract] Primary Purpose
> Opens a Universal VTT file (`.dd2vtt` / `.uvtt` / `.df2vtt`) as a battle map: picture + grid. Parsing lives in `domain/services/uvtt_map.dart`.

## Inputs / Outputs
**Inputs**
- File path picked in `battlemap_picker_flow.dart` (`FileType.any` on Android/iOS, which cannot filter these extensions).

**Outputs**
- `UvttImport`: picture in a temp folder, `cell`, `offsetX`, `offsetY`. `BattleMapNotifier.openUvttMap` applies it.

## Dependencies & Links
- Depends on: `MediaKind.battleMap` (10 MB)
- Used by: `battle_map_notifier.dart`, `battlemap_picker_flow.dart`
- Domain map: [[Combat-and-VTT]]
- Related: [[grid_canvas]]

## Key Logic / Variables
- Cell = picture width / `map_size.x` (falls back to `pixels_per_grid`); offset from the fraction of `map_origin`.
- Picture redrawn as PNG when a square exceeds 256 px, a side exceeds 8192 px, or it is over 10 MB.
- `line_of_sight`, `portals`, `lights` are NOT imported yet.
- With "add map" only the picture is combined; the grid is untouched.
