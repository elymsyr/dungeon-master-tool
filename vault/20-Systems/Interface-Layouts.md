---
type: system
domain: presentation
updated: 2027-01-02
tags: [system]
---

# Interface layouts — structure × palette × corners

> [!summary] What this is
> The look of the app is three independent settings, picked in Settings and mixed freely: the **structure** (`LayoutStyle`: `klasik`, `kitap`, `vitrin`), the **palette** (24 ids in `themePalettes`) and the **corners** (`CornerStyle`: `none`, `small`, `large`). Klasik is the app's earlier interface and must look the same as before; the other two rebuild the screens on the same providers and actions.

## Where it lives
- State: `UiState.layoutStyle`, `cornerStyle`, `themeName` (`ui_state_provider.dart`, SharedPreferences JSON). Missing keys read as `klasik` and, for the corners, as what the earlier theme came with (`cornerOfOldTheme`). Older releases ignore the two new keys and show an unknown palette id as `dark`, so the data reads both ways.
- `theme/palettes.dart` — `styledPalette(name, layout, corner)` builds a `DmToolColors`; `theme/palettes_classic.dart` holds the earlier themes' colours unchanged.
- `theme/app_style.dart` — what widgets ask the palette for: `isBook` / `isGallery` / `isStyled`, `headingFont`, `bodyFont`, `uiFont`, `r()` / `rad()`, `legible()` / `readable()`, `accentInk`, `headInk`, `dangerInk`, `primaryFill` / `onPrimaryFill`.
- `widgets/styled/` — the shared pieces: `kit.dart` (titles, buttons, tabs, art), `library.dart` (hub shelves), `world_frame.dart` + `nav.dart` (a world's frame), `codex_index.dart`, `card_page.dart`, `battle.dart`, `canvas_tools.dart` (tools that lie on a map), `pane.dart`, `form_head.dart`, `shelf.dart` (marketplace), `people.dart`, `reading_text.dart`.

## Rules the two new structures follow
- Tap opens; everything else an item offers is behind "…". Kural Kitabı: serif, rules instead of boxes, words as links. Vitrin: the art leads, pills and soft panels, tools float on the map.
- One main action per panel, in ink (`primaryFill`), not in the accent colour.
- Every branch is `palette.isStyled ? … : <the classic widget>`; a widget that may sit in a host without a palette asks with `extension<DmToolColors>()?.isStyled ?? false`.
- Colours are never set by hand on text: `legible` / `readable` lift them to the contrast the surface needs. `test/presentation/theme/style_contrast_test.dart` checks all 24 palettes in both structures.
- Dialogs are wrapped in `ReadingText`, which enlarges small print in the new structures only.
- Whatever the classic page hides or disables (joined worlds: no copy, export or share; free templates: no marketplace) has to be left out of the `StyledAction` lists as well.
- In a card's edit mode inputs always show their box (`cardBorderlessInputs: false`).

## Links
- [[World-and-Content]] · [[Character-System]] · [[Combat-and-VTT]] · [[Template-System]]
