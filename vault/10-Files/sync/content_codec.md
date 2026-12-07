---
type: file-note
domain: sync
path: flutter_app/lib/application/services/content_transfer/content_codec.dart
layer: application
language: dart
status: active
updated: 2026-12-05
tags: [file]
---

# `content_codec.dart`

> [!abstract] Primary Purpose
> İçerik aktarımının yerel yarısı: manifest üretimi, item okuma, item uygulama, medya listeleme ve yol yeniden yazımı. **Taşıma katmanını bilmez** — tek kullanıcısı `.dmtz` zip'i ([[content_archive]]); LAN eşlemesi Faz 6'da (2026-09-24) silindi, yalnız LAN'ın kullandığı `openMedia`/`writeMedia` da onunla gitti. Yazımlar repository'ler üzerinden gittiği ve `lib/data/repositories/` içinde hiç `enqueue`/`syncEngine` çağrısı olmadığı için buradan gelen içerik **Supabase outbox'ına düşmez**.
>
> 2026-09-21'de `lan_sync/lan_sync_session.dart`'tan buraya taşındı (sınıf `LanSyncSession` → `ContentCodec`, provider `lanSyncSessionProvider` → `contentCodecProvider`). Gerekçe: LAN Faz 6'da komple siliniyor, codec kalmalı — `docs/online-sync-redesign.md` §4.2. Davranış değişmedi; taşıma `lan_sync_loopback_test.dart` **değiştirilmeden** yeşil kalarak doğrulandı.

## Inputs / Outputs
**Inputs**
- Constructor: `Ref _ref` (→ `contentCodecProvider`).
- Reads: `worldsDao.getAll/getById/getByName`, `packagesDao.getAll/getById/getByName`, `worldCharactersDao.getAllChars/getById`, `campaignRepository.load`, `packageRepository.load`.
- Dosya sistemi: `AppPaths.worldsDir / packagesDir / charactersDir`.

**Outputs**
- Public API: `buildManifest()`, `loadItem(ref)`, `applyItem(item)`, `openMedia`, `resolveMedia`, `hasMedia`, `writeMedia`, `fileSha256`, `userBase`.
- Writes: `campaignRepository.save`, `packageRepository.save`, `characterRepository.save`, `worldsDao.setUpdatedAt`, `packagesDao.setUpdatedAt`; medya dosyaları.
- Invalidations: `campaignInfoListProvider`, `campaignMetadataProvider(worldId)`, `packageListProvider`, `characterListProvider.refresh()`.

## Dependencies & Links
- Depends on: [[content_item]], [[world_merge]], [[worlds_dao]], [[packages_dao]], `ui_state_provider.dart` (`exportWorldUiView` / `importWorldUiView`)
- Used by: [[content_archive]], [[content_archive_menu]]
- Domain map: [[Sync-and-Realtime]]
- System flow: [[Sync-and-Realtime]] (`.dmtz`)

## Key Logic / Variables
- **Online dünyaya birleştirme watermark'ı sıfırlar (2026-12-05, RAPOR-2 #6).** `_restoreSectionStamps` kartlara özgün damgalarını geri yazıyor; dosyadan gelen yeni kart son push'tan eskiyse hiçbir tura girmiyordu. Var olan dünya online'sa `WorldsDao.clearCloudPushAt` — sonraki push her satırı tarar, bulutta LWW eskiyi atar.
- **Eski dosya sorulur (2026-12-05, RAPOR-2 #3).** Karakter düz upsert, paket "bütün kartları sil, dosyadakileri yaz" ile uygulanıyor; tarih karşılaştırması yok. `newerLocal(ref)` bu cihazdaki karakter/paketin `updatedAt`'i dosyanınkinden yeniyse onu döner; `content_archive_menu.dart` `_import` o durumda "Bu dosya daha eski — değiştirilsin mi?" diye soruyor (kasıtlı eski yedeğe dönüş de mümkün kalsın diye sessiz atlama değil). Dünya sorulmaz: bölüm bölüm birleşiyor.
- **Template** (2026-10-11): manifest `user_templates` satırlarını (`updatedAt` = şemanın ISO `updatedAt`'i) listeler; payload = şema JSON'u; medya = `LocalMediaLocalizer.templateDir(id)` (kapak). `_applyTemplate` yalnız `isFreeTemplate` şemayı kabul eder, aynı id'yi dosyadaki haliyle değiştirir ve `userTemplatesProvider`'ı tazeler. Bkz. [[free_template]], [[template_provider]].
- **Rename klasörü `LocalMediaLocalizer.worldDir` ile bulur** — ham ad Windows'ta yasak karakter taşıyan dünyalarda medya klasörüne denk gelmiyordu.
- `userBase = dirname(AppPaths.worldsDir)` — `{dataRoot}` ya da `{dataRoot}/users/{uid}`. Medya yolları buna relatif taşınır, böylece iki cihazın profil klasörleri farklı olsa da eşleşir.
- `buildManifest()` built-in SRD paketini atlar (`srdCorePackageName`); world/paket `updatedAt` Drift kolonundan, karakter `WorldCharacterRow.updatedAt`'ten.
- **id-anahtarlı apply** — repository'ler ada göre arıyor (`_findByName`), aktarımın kimliği id. `getById` ile yerel ad bulunur; id yoksa ama aynı adda başka kayıt varsa `Ad (2)` ile ayrıştırılır.
- **Restamp:** `repository.save` her yazımda `DateTime.now()` basar; `setUpdatedAt(id, ref.updatedAt)` olmasa çekilen içerik anında "biz daha yeniyiz" görünüp geri push edilirdi. Karakterlerde gerekmez — `updatedAt` payload'ın içinde taşınır.
- **Yabancı yol** (`dropForeignPaths`, 2026-12-03): `applyItem` rebase'ten sonra arşivle gelmeyen (`item.media` dışı) ama bu cihazda var olan mutlak yolları — resimse ya da [[content_ref_index]] medya kökündeyse — boşaltır (markdown `dmt-img:` dahil). Gönderen alıcının diskindeki bir dosyayı yazıp [[local_media_localizer]] + [[content_ref_index]] ile buluta çıkaramasın. Medya kökü dışındaki resim olmayan yola ve diskte olmayan yola dokunulmaz.
- Kök yeniden yazımı `LocalMediaLocalizer.rebase(node, fromBase, toBase)` ([[local_media_localizer]]; 2026-10-09'a kadar burada `rewriteRoots`'tu, dünya kopyalama da kullansın diye taşındı): recursive, **alan adı bilmez**, gönderenin kökü altındaki her string — markdown'a gömülü `dmt-img:` resimleri dahil — yeniden yazılır, `dmt-asset://` / `dmt-public://` ref'lerine dokunulmaz. `\` ve `/` normalize edilir (Windows ↔ POSIX).
- `_worldExtras / _applyWorldExtras` — blob'da olmayan dünya parçaları: `installed_packages` bağlantıları ve `ui_view` (açık kartlar, filtreler, açık PDF sekmeleri, sağ sidebar, session sekmesi). `extras` da `rebase`'ten geçer. Apply tarafında da yalnız ekleme/güncelleme — peer'da olmayan paket bağlantısı yerelde kalır. `player_shell: true` (dünya oyuncu kabuğuysa, 2026-12-05): alıcıda yalnız yeni kurulan dünyayı kabuk işaretler ([[worlds_dao]] `markPlayerShell`, [[role_provider]]) — dosya var olan bir dünyayı kabuğa çeviremez.
- `buildManifest()` world satırına `viewUpdatedAt` ekler (`UiState.viewTouchedByWorld[worldId]` — Faz 2.5'ten beri anahtar id) — içerik değişmeden sadece görünüm değiştiğinde de eşleme tetiklensin diye. Alıcı bunu world satırının içerik `updatedAt`'ine yazmaz, UI state'e stamp'ler.
- Uygulanan dünya **açık dünyaysa** `activeCampaignProvider.reload()` çağrılır — `_data` bayat kalırsa bir sonraki otomatik kayıt senkronize edilen içeriği geri eziyordu (cloud restore'un "açık dünyanın içine geri yükle" yolunun aynısı).
- `resolveMedia` `p.isWithin` ile veri kökü dışına çıkan yolu **null** döndürür — yol geçişi savunması.
- **`_flushPending()`** — `buildManifest` / `loadItem` / `applyItem` girişinde `PendingWriteBuffer.flush()`. `combat_state` 500 ms, `mind_maps` 1000 ms, viewport 2000 ms gecikmeyle yazılıyor; eşleme o pencerede başlarsa payload da `worlds.updatedAt` de bayat okunuyor ve karşı cihaz taze veriyi eziyordu. Apply tarafında da gerekli — bekleyen yerel yazım apply'dan sonra fire edip geleni geri yazardı.
- **Bölüm bazlı birleştirme** — dünya alıcıda da varsa `mergeWorldPayloads` (`world_merge.dart`) çağrılır; entity/session/`map_data` damgaları granüler tabloların `updated_at` sütunlarından, settings anahtarları blob içindeki `_section_updated_at`'ten (`_sectionStamps`). Damgalar `extras.section_stamps` ile taşınır. Birleşim sonrası `_restoreSectionStamps` satır damgalarını geri yazar — bulk `save()` hepsini `now()` yapıyor.
- **`LocalMediaLocalizer.localizeWorldPayload`** — `loadItem` içinde, `_mediaFor`'dan önce. Veri kökü dışındaki ham yollar (`.../Downloads/map.png`) dünyanın `media/` klasörüne kopyalanır ve payload yeniden yazılır; değişiklik olduysa dünya kaydedilir. Bu olmadan battle map / mindmap resimleri taşınmıyordu, çünkü `_mediaFor` yalnız veri kökü altını tarıyor. Bu yalnız **onarım** geçişi: yeni seçimler zaten seçim anında koşulsuz kopyalanıyor (bkz. [[local_media_localizer]]).
- `_collectContentBlobs` payload'daki `dmt-asset://` / `dmt-public://` / `dmt-content://` ref'lerinin sha'sını çıkarıp (`AssetRef.contentSha`) `cache/content/{sha}.bin` blob'unu da medya listesine ekler. Online dünyada resim baytları dünya klasöründe değil bu önbellekte durduğu için, bunlar olmadan karşı cihazda görsel boş kalıyordu.
- `fileSha256` akış üzerinden (`sha256.bind(file.openRead())`), dosya belleğe alınmaz.

## Notes
- ponytail: yeniden adlandırma taşınmaz. Silme birleştirmede de yayılmaz — tombstone yok, A'da silinen bir entity B'de duruyorsa geri gelir; veri kaybetmemeyi hayalet satıra tercih ediyoruz.
- Test: `test/application/services/content_transfer/content_archive_test.dart` (LAN loopback testi Faz 6'da LAN'la birlikte silindi).
