---
type: file-note
domain: media
path: flutter_app/lib/application/services/unused_media_sweeper.dart
layer: application
language: dart
status: active
updated: 2027-01-02
tags: [file]
---

# `unused_media_sweeper.dart`

> [!abstract] Primary Purpose
> Dünyanın `media/` ve `files/` klasörlerinde **hiçbir yerden referans verilmeyen** dosyaları siler. [[local_media_localizer]] seçilen her dosyayı dünyanın kendi klasörüne kopyaladığı için, resmi kaldırma yolları (`cleanupMapImageRef`, `cleanupRemovedEntityImageRef` — ikisi de yalnız **bulut** nesnesini siler) yerel kopyayı sahipsiz bırakıyordu. `.dmtz` dünya klasörünün tamamını taşıdığı için o çöp her kopyaya gidiyor.

## Inputs / Outputs
**Inputs**
- Constructor deps: `AppDatabase` (yalnız `trashDao` okunur).
- Reads: dünya payload'ı (çağırandan gelir), `trash_items.payload_json`, dosya sistemi listelemesi.
- Triggers: dünya **açılışı** (`ActiveCampaignNotifier.completeLoad`, fire-and-forget) ve **kapanışı** (`main_screen._exitToHub`, pending flush'tan sonra await'li).

**Outputs**
- Public API: `sweepWorld({worldId, payload})` → silinen dosya sayısı; `unusedMediaSweeperProvider`; `UnusedMediaSweeper.graceWindow`.
  - **`worldId`, ad değil** (Faz 2.5): klasör isimle anahtarlıyken aynı adı taşıyan iki dünya aynı klasörü paylaşırdı ve burası ötekinin dosyalarını referanssız sayıp silerdi. Bkz. [[local_media_localizer]].
- Writes: `{worldsDir}/{worldId}/media/` ve `{worldsDir}/{worldId}/files/` altında dosya **silme**. Başka hiçbir yere dokunmaz.

## Dependencies & Links
- Depends on: [[local_media_localizer]] (klasör adları), `trash_dao.dart`
- Sıra: önce silinebilecek kadar eski dosya var mı bakılır (yoksa dünya hiç taranmaz), sonra dünya 4 ms'lik dilimlerle taranır; öksüz dosya çıkarsa silmeden önce çöp kutusu ve dünya tek parça yeniden taranır.
- Used by: [[campaign_provider]] (`sweepUnusedMedia`), `main_screen.dart`
- Domain map: [[Media-and-Assets]]
- System flow: [[Sync-and-Realtime]] (`.dmtz`)

## Key Logic / Variables
- **Neden silme anında değil süpürge:** `AssetImporter` ad + boyut ile dedupe ediyor, yani aynı dosyayı iki yere koyunca **tek kopya** paylaşılıyor. Kaldırma anında silmek diğer referansı kırardı. Süpürge bütün ağacı gördüğü için bu sorunu yaşamıyor ve daha önce birikmiş çöpü de temizliyor.
- **Üç güvenlik katmanı:**
  1. Yalnız `media/` + `files/` süpürülür — ikisi de tamamen `LocalMediaLocalizer` üretimi. Kullanıcının orijinal dosyasına ve `pdfs/` kütüphanesine asla dokunulmaz.
  2. `trash_items` payload'ları (entity / character / world / package) da referans sayılır → çöpten geri alınan bir entity'nin resmi yerinde durur. JSON decode edilmez; `\\` kaçışları düzeltilip ham metin taranır — false positive zararsız (dosya korunur), false negative tehlikeli olurdu.
  3. **`graceWindow = 10 dk`** — bu süre içinde değiştirilmiş dosyalar atlanır. `.dmtz` import dosyayı payload'dan önce yazabiliyor; bekleyen debounce yazımı da henüz diske inmemiş olabilir.
- **Sıralama invariantı:** çağırmadan önce `PendingWriteBuffer.flush()` çalışmalı. Kapanış kancası flush'tan sonra, açılış kancası `completeLoad`'un kendi flush'ından sonra.
- Yol karşılaştırması `p.canonicalize` ile (Windows'ta büyük/küçük harf duyarsız).
- **Markdown'a gömülü resimler:** `@resim` ile eklenen `![alt](dmt-img:<percent-encoded ref>)` yolu string'in tamamı olmadığından düz taramada görünmez; `mention_text.dart` → `markdownImageRefs` ile çözülüp referans sayılır. Aksi hâlde cihazdan yalnız markdown'a yüklenen dosya silinirdi.
- Best-effort: hiçbir hata dünya açılışını/kapanışını bozmaz, `debugPrint` ile yutulur.

## Notes
- Karakter medyası (`{charactersDir}/{id}_*`) ve paket klasörleri **süpürülmüyor** — süpürge dünya kapsamında çalışıyor.
- Dünya silindiğinde klasörün tamamı zaten silinmiyor (eskiden beri böyle); bu ayrı bir konu.
