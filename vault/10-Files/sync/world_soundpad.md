---
type: file-note
domain: sync
path: flutter_app/lib/application/providers/world_soundpad_provider.dart
layer: application
language: dart
status: active
updated: 2027-01-02
tags: [file]
---

# `world_soundpad_provider.dart`

> [!abstract] Primary Purpose
> Ortak Soundpad: DM'in dünyaya eklediği sesler (müzik, ortam, efekt) online oyuncularda aynı komutla çalar. Ses akmaz; dosya önceden iner, canlıda yalnız "neyi çal" gider.

Birlikte çalışanlar: `domain/entities/audio/world_soundpad.dart` (model), `application/services/world_soundpad_service.dart` (yerel ses → dünya öğesi, eksikleri indirme), `application/services/soundpad_share_service.dart` (Supabase), `data/services/soundpad_sources.dart` (hangi ses mağazadan indi), `presentation/screens/soundpad/soundpad_library_screen.dart` (Soundpad'im), `presentation/widgets/world_sound_widgets.dart`.

## Inputs / Outputs
**Inputs:** `world_settings.settings_json['soundpad']` (`WorldSettingsDao.watchKey`, başka anahtarın kaydıyla uyanmaz), yerel tema/kütüphane, `soundpadStateProvider`, Realtime `dmt:soundpad:{worldId}`, RPC `get_world_soundpad`.

**Outputs:** `world_soundpad` upsert (DM), `worldSoundExtrasProvider` (oyuncuda dünyadan inen sesler), medya yükleme `WorldMediaSync`.

## Dependencies & Links
- Depends on: [[world_media_sync]], [[soundpad_loader]], [[soundpad_engine]], [[soundpack_catalog_service]]
- Domain map: [[Sync-and-Realtime]]

## Key Logic / Variables
- Liste dünya ayarında durur; `mirrorTables.mediaCols` sayesinde `dmt-content://` dosyaları buluta çıkar ve `prune` silmez. Listeyi yazan, `activeCampaignProvider` `data` haritasını da günceller (yoksa eski hali geri yazılır).
- Mağaza sesi yüklenmez, oyuncu katalogdan indirir. DM'in kendi sesi yüklenir (dosya başı 10 MB; kota dolarsa listeden çıkar).
- DM oturumu: liste/çalan durumu yayınlar, 20 sn'de bir heartbeat, çıkarken sessiz durum. Oyuncu: 60 sn haber yoksa susar.
- Kanal hata/zaman aşımında geri çekilmeli yeniden kurulur (1–30 sn).
- Oyuncu paneli: masaüstünde sağ panel, telefon/tablette nota düğmesiyle alttan açılır (`player_main_screen.dart`).
- Kanal ayrı: migration uygulanmamışsa diğer senkron bozulmaz.
- Dünya sesleri penceresi Müzik/Ortam/Efekt sekmeli düz liste; her sesin altında kaynağı, sekmede o türü ekleme düğmesi (Soundpad'im o sekmede açılır).
- Mağaza: indirmeden dinleme (`soundPreviewProvider`, paketin ilk ses dosyasını belleğe indirir). Yazar `displayPackAuthor` ile gösterilir (`DMT` → `Behind Goblin`, üçüncü taraf paketlerde lisans).
- Müzik ekleme (`ThemeBuilderDialog`): ad + dosya yeter, katman ve durumlar isteğe bağlı bölümde; telefonda tam ekran.
- Ses kartları (`widgets/sound_card.dart`, mağaza ve Soundpad'im): kapak, sağ üstte tür rozeti, ad, kaynak/boyut, açıklama, Dinle + İndir. Mağaza kapakları uygulamayla gelir (`assets/soundpack_covers/<paket id>.jpg`; yeni pakete buraya görsel eklenir, yoksa tür simgesi). Kendi seslerinin açıklama/kapağı `data/services/soundpad_meta.dart` (`{soundpadRoot}/meta.json` + `covers/`), yalnız yerelde.
- Sonradan giren oyuncuda loop baştan başlar; saniye eşitlemesi yok.
- Yayınlanan (mağaza) dünya kopyasından `soundpad` anahtarı çıkarılır.
