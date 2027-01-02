---
type: file-note
domain: media
path: flutter_app/lib/data/services/first_party_art_service.dart
layer: data
language: dart
status: stable
updated: 2027-01-02
tags: [file]
---

# `first_party_art_service.dart`

> [!abstract] Primary Purpose
> `dmt-art://{uuid}.webp` ref'lerini diskteki bir dosyaya çözer — built-in SRD ve resmî Open5e paketlerinin `tool/art_gen` üretimi kart görselleri (7413 adet). İki kaynağa bakar: önce app bundle (`assets/art/srd/`, sadece SRD'nin 1572 görseli — 2026-09-15'te sıradan ekipman/binek/taşıt/hayvan 325 görseli eklendi), sonra paket kurulurken tek zip hâlinde inip açılan kurulum cache'i (`cacheDir/art/`). Okuma anında ağa çıkılmaz — R2'de görsel başına obje tutulmuyor, sadece paket başına zip var. Ref hangi görselin nerede olduğunu **taşımaz** — bundle kapsamı değişince veri migrasyonu gerekmesin diye.

## Inputs / Outputs
**Inputs**
- Constructor deps: [[first_party_catalog_service]] (`downloadCatalogTo` — zip'i belleğe almadan doğrudan diske stream'ler).
- Reads: `rootBundle` (`assets/art/srd/{uuid}.webp`); `AppPaths.cacheDir/art/` disk cache.
- Supabase / CDC: yok. Auth: yok — catalog GET public.
- Triggers: [[asset_ref_resolver]] `resolve()` bir `dmt-art://` ref gördüğünde.

**Outputs**
- Public API: `resolve(String name) → Future<File?>`; `prefetchBundle(...)`; `loadBundledList()` / `bundledAsset(name) → String?`; `bundleDir` sabiti.
- Writes: `cacheDir/art/{uuid}.webp` (tmp + rename).
- Events / Drift / Supabase yazımı: yok.

## Dependencies & Links
- Depends on: [[first_party_catalog_service]], `core/config/app_paths.dart`, `package:path`
- Used by: [[asset_ref_resolver]] (`firstPartyArtServiceProvider`, `first_party_catalog_provider.dart` içinde)
- Domain map: [[Media-and-Assets]]
- System flow: [[Media-Storage-Tiers]], [[Content-Pipeline]]
- Spec / reference: `tool/art_gen/OPERATIONS.md`

## Key Logic / Variables
- **Kaynak sırası** disk cache → app bundle. Catalog'a tek tek istek YOK. `rootBundle.load` miss'te fırlatır, yakalanır; bu yüzden bundle'da olmayan ~6.2k görsel için ilk çözümde bir yakalanmış exception vardır (dosya başına bir kez, sonrası disk cache).
- **Cache** `AppPaths.cacheDir/art/{uuid}.webp`. Yazma `tmp + rename` — yarıda kalan indirme sonsuza dek servis edilen bozuk dosya bırakmasın.
- **`prefetchBundle(bundleKey, names)`** — kurulumun tek art yolu. Paket başına R2'de hazır duran zip'i (`catalog/art-bundle/{slug}@{ver}.zip`, üreteci `tool/art_gen/pack_art_bundles.py`) `downloadCatalogTo` ile **doğrudan diske** indirir (en büyük arşiv ~100 MB; tamamını `BytesBuilder` ile RAM'e almak mobilde OOM'du — 2026-09-07'de düzeltildi), sonra `InputFileStream` ile stream'leyerek cache dizinine açar. **Neden zip:** tek tek indirmede 1000+ istek worker'ın public catalog rate limit'ini (300/dk/IP) aşıyordu. Bundle'daki (SRD) görseller zip'e girmez.
- **Bundle görselleri ekrana doğrudan asset'ten gelir** (`loadBundledList()` + `bundledAsset(name)`, `AssetRefImage` kullanır): dosyaya kopyalanmaz. `resolve()` yalnız `File` isteyen yerler için kopyalar.
- **Görsel başına indirme yolu yoktur.** `catalog/art/*.webp` objeleri R2'den kaldırıldı; zip inmezse görsel gelmez, kurulum yine de başarılı sayılır (ref pack'te kalır).
- **Path guard:** `name` içinde `/`, `\`, `..` varsa null. Ref pack verisinden geliyor, cache dizininin dışına yazamamalı.
- **Bundle görselleri diskte iki kez yer kaplar** (APK içinde + cache'te), çünkü Flutter asset'i `File` olarak açılamaz. Sadece görüntülenenler için, cache silinebilir.
- Bundle q50 (~63 MB), zip'lerdeki kopya orijinal q82. Aynı uuid, farklı kalite — bundle bir optimizasyon.
- **`sweepUnreferenced(db)`** — paket/dünya silindikten sonra `cacheDir/art/` altında hiçbir canlı referansın (`package_entities`/`world_entities` `image_path`, `trash_items`/`world_characters` payload'ı) göstermediği dosyaları siler. **Best-effort:** her hatayı kendi içinde yutar ve 0 döner — silme transaction'ı zaten commit edildiği için cache GC hatası (ör. `AppPaths.cacheDir` set değil → `LateInitializationError`) silmeyi başarısız göstermemeli. Çağıranlar: `WorldRepositoryImpl._purgeWorld`, `PackageRepositoryImpl._purgePackage`.
- **LRU/kota yok:** `ContentStore` sha-adresli, art ref'leri uuid-adresli olduğu için oraya girmiyorlar. Tüm bestiary gezilirse cache 762 MB'ye kadar büyüyebilir.

## Notes
- Görselleri `tool/art_gen/generate.py` üretir; `bundle_srd_art.py` bundle'ı, `stamp_art_refs.py` pack ref'lerini, `pack_art_bundles.py` paket başına art zip'ini üretip R2'ye yükler ([[publish_catalog]] onu kendisi çağırır; `cloudflare/upload_art.sh` 2026-09-12'de silindi — tekil `catalog/art/*` objeleri artık tutulmuyordu).
- SRD tarafında ref'i `srd_core_pack.dart` pass 1 basıyor (`_artedSlugs`), pack asset'lerinde ise `stamp_art_refs.py`.
