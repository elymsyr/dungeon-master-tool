---
type: file-note
domain: sync
path: flutter_app/lib/application/services/content_transfer/content_item.dart
layer: application
language: dart
status: active
updated: 2026-12-15
tags: [file]
---

# `content_item.dart`

> [!abstract] Primary Purpose
> İçerik aktarımının veri sözleşmesi — saf Dart, hiçbir taşıma katmanına bağlı değil. `.dmtz` zip'inin üç tipi.

## Inputs / Outputs
**Inputs** — JSON map'ler (`fromJson`), DB satırlarından kurulan nesneler.
**Outputs** — `toJson()` map'leri; `ContentItemType` ↔ wire string çevirisi.

Tipler:
- `ContentItemType { world, package, character, template }` (`template` = free template, 2026-10-11) + `contentItemTypeFromWire/ToWire`.
- `ContentItemRef` — kimlik satırı: `type, id, name, updatedAt, viewUpdatedAt?, renamedAt?`. `updatedAt` **milisaniyeye yuvarlanır** (JSON round-trip'te mikrosaniye farkı iki tarafın aynı içeriği farklı sanmasına yol açıyordu). `effectiveUpdatedAt` = içerik ve görünümün yenisi; LWW karşılaştırması bunu kullanır.
- `ContentMediaEntry` — `path` (veri köküne göreli, POSIX ayırıcı) + `sha256` + `size`. `source` (2026-12-15) yalnız export içi, tele yazılmaz: baytlar `path`'ten farklı bir yerde duruyorsa (özgün dosya) okunacak mutlak yol.
- `ContentItemPayload` — `ref` + `payload` (repository blob'u) + `dataRoot` (**gönderenin** kökü) + `media` + `extras`. `missingMedia` (2026-12-15) yalnız export içi: arşive giremeyen uzak resim sayısı.

## Dependencies & Links
- Depends on: — (saf Dart)
- Used by: [[content_codec]], [[content_archive]]
- Domain map: [[Sync-and-Realtime]]
- System flow: [[Sync-and-Realtime]] (`.dmtz`)

## Key Logic / Variables
- **`template`** (2026-10-11): kullanıcının free template'i ([[user_templates_dao]]). Yerleşik template taşınmaz.
- `extras` yalnız dünya için dolu: `installed_packages`, `ui_view`, `section_stamps`. Blob cloud-backup kontratı olduğu için genişletilmedi, bunlar yanına ayrı bölüm olarak takıldı. `dataRoot` yeniden yazımı payload ile aynı şekilde `extras`'a da uygulanır.
- `dataRoot` alıcı tarafta prefix takasının girdisi — `ContentCodec.rewriteRoots(payload, item.dataRoot, userBase)`.

## Notes
- 2026-09-21'de `lan_sync_protocol.dart`'tan çıkarıldı (`Lan*` → `Content*`). LAN Faz 6'da silinirken codec'in sözleşmesi kalmalı; LAN 2026-09-24'te silindi. Bkz. `docs/online-sync-redesign.md` §4.2.
- Test: `test/application/services/content_transfer/content_archive_test.dart` (zip round-trip). `diffManifests` testi LAN protokolüyle birlikte silindi.
