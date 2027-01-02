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

## Getting around
- Phone: what does not fit the bottom bar is behind a last entry, "More" (`StyledBottomNav._rest`). In a world the bar holds Codex, Session, Map; the rest is in the sheet, and the one that is open takes the last place.
- Session on a phone is one tab with two named sides, Combat and Battle Map (`StyledSwitch`). The hidden side is `Offstage` with its tickers off; painting the map under the list cost a frame's worth of time.
- World map and mind map: one `CanvasBar` with named tools; "Add" drops things in the middle of the view. Long press still adds at the finger.

## Speed
Measured in a profile build on a desktop with a software GPU (360×780 at 2x), so only the ratios mean something.
- **No `BackdropFilter`.** The floating bars of Vitrin blurred what was under them on every frame and tripled the raster time (14–29 ms → 57–96 ms). `Glass` is an almost opaque panel now. No `ShaderMask` or `Opacity` over a scrolling page either.
- **Pictures are decoded to the box they fill** (`CoverImage`, `extent` on `AssetRefImage` / `StyledArt` / `styledArt`). Give `extent` whenever the box size is known.
- Entity equality uses `jsonEquals` (identity first, no allocation) and the codex list sorts `EntitySummary` objects, not records: with 3000 cards the two cost 130 ms when a world opened.
- **No gradients on the styled pages.** `FadePaint` draws fades as coloured corners. One gradient as wide as the page cost a third of the frame, a grid of gradient placeholders 30 ms of 42.
- **No blurred text shadows on maps.** `mapTextOutline` instead: each blurred `Shadow` is a blur pass per frame, and a battle map with two dozen tokens had seventy (62 ms → 27 ms). Map grids are one path, mind map dashes ready `Vertices`; world map pins have a `RepaintBoundary` so that a pan doesn't draw the labels again.
- **Long forms grow over frames.** `SpreadColumn` (entity card, settings, theme picker) builds the first screen at once and the rest in the frames right after, one column per frame.
- **Fonts are declared in `pubspec.yaml`, never loaded at run time**: a font that arrives later lays out every text again. Dice digits are the `Dice <Family>` families.
- **`settings_json` is never decoded to read or write one key** (`WorldSettingsDao.watchKey` / `readKeys` / `writeKeys`, SQLite does it on its own isolate). With the schema copy the blob is close to 1 MB, and every hit point, turn and map nudge decoded it twice on the UI thread. Opening a world decodes it in `Isolate.run`.
- `test/presentation/theme/paint_cost_test.dart` keeps blurs, gradients and blurred map labels from coming back.

## Links
- [[World-and-Content]] · [[Character-System]] · [[Combat-and-VTT]] · [[Template-System]]
