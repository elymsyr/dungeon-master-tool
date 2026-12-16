---
type: file-note
domain: sync
path: flutter_app/lib/application/services/content_transfer/content_archive.dart
layer: application
language: dart
status: active
updated: 2026-12-15
tags: [file]
---

# `content_archive.dart`

> [!abstract] Primary Purpose
> `.dmtz` — hesapsız, internetsiz içerik aktarımı. Bir dünya / paket / karakter tek bir zip'e girer, başka bir kurulumda geri açılır. Yedek alma, cihaz değiştirme, DM'in dünyasını oyuncuya dosya olarak verme.

## Inputs / Outputs
**Inputs**
- `exportContentArchive(codec, type, path, {id, name, onMediaProgress})` — seçili item'ı bulup yazar; `id` yoksa `name` ile eşleşir (`PackageInfo` id taşımıyor). Önbellekte olmayan bulut resimlerini yazmadan önce indirir ([[content_codec]] `_collectContentBlobs`); item yoksa `null`, varsa `ContentArchiveExportResult(ref, missingMedia)` (2026-12-15'e kadar `bool`).
- `ContentArchive.open(path)` — zip'in JSON girdilerini okur; medya baytları zip'te kalır. JSON girdileri `CappedOutputStream` (`core/utils/capped_decode.dart`) ile parça parça açılır; 256 MB'ı geçen girdi (zip bombası) `unreadable` hatası verir.

**Outputs**
- Diskte `.dmtz` dosyası; `ContentArchive.item` ([[content_item]]'daki `ContentItemPayload`); `ContentArchiveImportResult(ref, mediaWritten, mediaSkipped)`.
- Hata: `ContentArchiveException(ContentArchiveError.unreadable | unsupportedFormat)`.

Zip düzeni:
```
manifest.json   ref alanları + format / data_root / app_version / media
payload.json    repository.load() blob'u
extras.json     yalnız dünya — installed_packages, ui_view, section_stamps
media/<yol>     baytlar; manifest.data_root'a göreli
```

## Dependencies & Links
- Depends on: [[content_codec]], [[content_item]], `archive: ^4.0.9` (zaten bağımlılık), [[local_media_localizer]] (`dirSafe` → dosya adı)
- Used by: [[content_archive_menu]] — hub Dünyalar/Paketler sekmeleri ve karakter düzenleyici
- Domain map: [[Sync-and-Realtime]]
- System flow: [[Sync-and-Realtime]]

## Key Logic / Variables
- **Medya tavanı** (2026-12-03): girdi diske `_CappedFileStream` ile manifestin bildirdiği `size` kadar açılır, fazlası (zip bombası) `InflateLimitException` → dosya silinir, `mediaSkipped`. Bildirilen toplam `kMaxArchiveMediaBytes` (8 GiB) üstündeyse `applyTo` `unreadable` fırlatır. `size` `.dmtz`'nin ilk sürümünden (2026-09-21) beri yazılıyor.
- **Yol taşınabilirliği için yeni kod yok.** Manifest export eden makinenin `dataRoot`'unu yazıyor, import `LocalMediaLocalizer.rebase` ile kendi köküne çeviriyor.
- Export medyayı **diskten akıtır** (`ZipFileEncoder.addFile`), belleğe almaz. Manifest yalnız gerçekten pakete giren dosyaları listeler; kaybolmuş bir dosya import tarafında "eksik" sayılmasın.
- `manifest.format` bilinmiyorsa **sessiz kabul yok** — `unsupportedFormat` atar. `kContentArchiveFormat = 1`.
- Import her medya için: veri kökü dışıysa atla (yol geçişi savunması) → aynı içerik zaten varsa atla → yazıp **sha doğrula**, tutmazsa dosyayı sil ve atlananlara say.
- Çakışma çözümü ayrı kod değil: `ContentCodec.applyItem` yerelde aynı id varsa `mergeWorldPayloads` ile **bölüm bazlı birleştiriyor** (silme yaymıyor). Yani import yıkıcı değil ve import diyaloğu gerekmiyor.
  - **Dünyada isim çakışması artık çözülmüyor** (Faz 2.5): kimlik id, iki dünya aynı adı taşıyabilir. `(2)` ekleme yalnız **paketlerde** kaldı — paket hâlâ adla anahtarlı.

## Notes
- **ponytail:** aynı yolda farklı içerikli yerel bir dosya varsa üzerine yazılmıyor. Yol `worlds/<isim>/media/...` olduğu için, isim çakışmasından `(2)` olarak açılan bir import yerel dünyanın resmini ezerdi. Tavan: o durumda import edilen kopya yereldeki resmi gösterir. Gerçek çözüm import sırasında dünya klasörünü de yeniden adlandırmak — dünya kimliği işiyle (Faz 2.5) ucuzluyor.
- Mobilde de kaydetme diyaloğu açılır: arşiv geçici dosyaya yazılır, `FilePicker.saveFile(bytes:)` seçilen konuma kaydeder (bkz. [[content_archive_menu]]).
- "Kopya olarak içe aktar" **yok**: `world_entities` birincil anahtarı global `{id}` olduğu için yeni id'li bir kopya, upsert sırasında var olan dünyanın entity satırlarını kendine çekerdi. Aynı gizli hata `WorldRepositoryImpl.copy`'de de duruyor.
- `writeContentArchive` medya girdisinin baytlarını `ContentMediaEntry.source` varsa oradan, yoksa `resolveMedia(path)`'ten okur; zip'teki yol her zaman `path`.
- Test: `test/application/services/content_transfer/content_archive_missing_media_test.dart` — önbellekte olmayan blob'un indirilip arşive girdiği, özgün dosyanın store'a kopyalanmadan store yoluyla taşındığı, bulunamayanın `missingMedia`'da sayıldığı.
- Test: `test/application/services/content_transfer/content_archive_test.dart` — export/import **iki farklı `AppPaths.dataRoot`** arasında; resmin baytları ve yeniden yazılan yol doğrulanıyor.
