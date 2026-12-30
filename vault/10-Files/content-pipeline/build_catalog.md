---
type: file-note
domain: content-pipeline
path: flutter_app/tool/catalog_publish/bin/build_catalog.dart
layer: tool
language: dart
status: stable
updated: 2026-12-30
tags: [file]
---

# `build_catalog.dart`

> [!abstract] Primary Purpose
> Offline CLI that emits `assets/first_party/manifest.json` — the index the app reads to browse the first-party "Official Content" catalog. Each entry describes one installable item and carries BOTH a `bundled_asset` (Flutter asset path, offline fallback) and an `r2_path` (the gzipped object the publish CLI uploads under R2 `catalog/`), so the app works online (R2, fresh + updatable) and offline (bundled) with no payload duplicated in the binary.

## Inputs / Outputs
**Inputs**
- `assets/open5e_packs/manifest.json` (built by [[build_packs]]) — seeds the catalog's `package` entries; errors out if missing.
- Each `assets/open5e_packs/*.pkg.json` metadata (title, version, publisher, license, counts).
- Optional hand-authored sources under `assets/first_party/<world|character|template|sound>/*.json` (+ optional `*.meta.json` sidecars).
- Optional `assets/first_party/banners/banner-credits.yaml` (slug → creator/link image attribution).
- `assets/worlds/manifest.json` + each bundled world's own `manifest.json` (and its `<slug>.pkg.json` for entity counts) — the `world` entries.

**Outputs**
- `assets/first_party/manifest.json` — `{catalog_version: '2026-06-01', entries: [...]}`.

## Dependencies & Links
- Depends on: [[build_packs]] output, `package:yaml`, `dart:io`/`dart:convert`.
- Used by: [[publish_catalog]] (consumes the manifest); `first_party_catalog_service` (app reads it online→cache→bundled).
- Domain map: [[Content-Pipeline]]
- System flow: [[Pack-Build-Two-Pass-Refgraph]]
- Spec / reference: [[catalog-publish-ops]], [[Content-Licenses]]

## Key Logic / Variables
- Constants: `_open5eDir = 'assets/open5e_packs'`, `_firstPartyDir = 'assets/first_party'`, `_catalogVersion = '2026-06-01'`.
- `_packageEntries`: one `item_type: 'package'` entry per Open5e pack. `bundled_asset` reuses the existing open5e asset (no copy); `r2_path = 'package/<slug>@<version>.json.gz'` (versioned, immutable); also records `size_bytes`.
- `_handAuthoredEntries`: scans the 4 hand-authored types (`world`, `character`, `template`, `sound`); each `<slug>.json` payload's optional `<slug>.meta.json` supplies catalog fields, else filename + sane defaults; `r2_path = '<type>/<slug>@<version>.json.gz'`.
- `_worldEntries`: one `item_type: 'world'` entry per bundled world under `assets/worlds/`. A world is a **directory**, not a file, so the entry differs from a package's in four ways:
  - `bundled_dir` (`assets/worlds/<dir>`) replaces `bundled_asset` — the offline fallback is the whole dir.
  - `r2_path = 'world/<slug>@<version>.json.gz'` holds an **envelope** (`{manifest, world_blueprint, character_blueprint}`) built by `buildWorldEnvelope` in `tool/catalog_publish/world_payload.dart`, shared with [[publish_catalog]] so the recorded `size_bytes` matches what is uploaded.
  - `media[]` = `{rel, r2_key, size_bytes}` per file, `r2_key = 'world-media/<slug>@<version>/<rel>'`. A path in the manifest with no file on disk is a **hard exit(2)** — same rule as [[convert_blueprint]].
  - `external_files[]` = files referenced but deliberately NOT hosted. Today only the adventure PDF: it is `all-rights-reserved`, so `worldMediaPaths` drops every `*.pdf` and the entry carries the publisher's free-download `files.pdf_url` instead. `pdf_url` is also excluded from media collection — it is a link, not a path.
  - Store-facing fields the package entries lack: `description`, `author`, `source_url`, `cover_image`.
- `_bannerCredits`: parses `banner-credits.yaml` `credits:` map; attaches `banner_credit` (`{creator, link}`) to entries whose slug matches, so the install dialog can show a clickable image credit.

## Notes
- Since 2026-12-30 the repo ships no bundled worlds (`assets/worlds/manifest.json` is empty; third-party adventures were removed).
- Worlds ship BOTH bundled (the app carries `assets/worlds/`, so an offline install works) and on R2 (the updatable source). Re-publishing a changed world requires bumping its `version` — the versioned R2 objects are immutable.
- Per the First-Party Catalog memory (P1-P6 shipped): the worker `catalog/*` routes give public read + admin write; the worker is NOT yet deployed. P7 (template + sound persistence) deferred. v1 seeds purely from the 22 Open5e packs.
