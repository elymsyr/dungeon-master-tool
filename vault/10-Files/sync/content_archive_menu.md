---
type: file-note
domain: sync
path: flutter_app/lib/presentation/widgets/content_archive_menu.dart
layer: presentation
language: dart
status: active
updated: 2026-12-15
tags: [file]
---

# `content_archive_menu.dart`

> [!abstract] Primary Purpose
> `.dmtz` dışa/içe aktarmanın tek giriş noktası. Hub'ın Dünyalar ve Paketler
> sekmelerinde iki eylemli bir düğme, karakter düzenleyicide yalnız dışa
> aktaran bir ikon düğmesi. Dosya seçimi, [[content_archive]] çağrısı,
> sonucun snackbar'a yazılması ve doğru liste provider'ının invalidate
> edilmesi burada.

## Inputs / Outputs
**Inputs**
- Parametreler: `type` (`ContentItemType`), `selectedId`, `selectedName`, `showImport`.
- Providers: `contentCodecProvider`; invalidate için `campaignInfoListProvider` / `packageListProvider` / `characterListProvider`.
- `FilePicker` — her platformda `saveFile`/`pickFiles`; mobilde `saveFile` baytları istediği için arşiv önce `getTemporaryDirectory`'ye yazılır.

**Outputs**
- Diske `.dmtz` yazar ya da okur; uygulanan içerik [[content_codec]] üzerinden Drift'e iner.
- Snackbar: `contentArchiveExported` / `contentArchiveExportedWithMissing` (indirilemeyen resim sayısı) / `contentArchiveImported` / `…WithSkips` / `…Unsupported` / `…Failed`.
- Export sırasında eksik resim indirmesi yükleme kartında `contentArchiveFetchingMedia(done, total)` + ilerleme çubuğu olarak görünür; indirme bitince mesaj `contentArchiveExporting`'e döner (2026-12-15).

## Dependencies & Links
- Depends on: [[content_archive]], [[content_codec]], [[content_item]]
- Used by: `hub/worlds_tab.dart`, `hub/packages_tab.dart`, `characters/character_editor_screen.dart`
- Domain map: [[Sync-and-Realtime]]

## Key Logic / Variables
- `ContentItemType.template` importu `userTemplatesProvider`'ı tazeler (Templates sekmesi, 2026-10-11).
- **Görünüm temadan gelir, widget'ta sabit değer yoktur.** Tetikleyici `CompactableButton` (`widgets/compactable_button.dart`) — geniş ekranda gerçek bir `OutlinedButton.icon`, 480 dp altında etiketi düşüp `Tooltip`'e inen simge düğmesi (satırdaki "Kopyala"/"Sil" ile aynı davranış; dört etiket mobilde yan yana sığmıyordu). Her iki hâlde de `OutlinedButton` — yanındaki "Kopyala" ile aynı widget türü, dolayısıyla yükseklik, kenarlık, zemin, köşe yarıçapı, dolgu ve hover/press renkleri `outlinedButtonTheme`'den okunur ve her temada kendiliğinden doğrudur.
  - İlk sürüm çıplak bir `PopupMenuButton`'dı. Onun tetikleyicisi içeride bir `IconButton`: kenarlıksız, zeminsiz, 48×48 — komşusu 137×48 iken satırda sırıtıyordu.
  - Menü `MenuAnchor` ile **değil** `showMenu` ile açılıyor: uygulamanın öbür dokuz menüsü `PopupMenuButton` ve tema `popupMenuTheme` tanımlıyor; `MenuAnchor` o yüzeyi almaz, tek başına farklı görünürdü. Konum hesabı `PopupMenuButton`'ın kendi içinde yaptığının aynısı.
- **Tek eylem kalınca menü yok.** `showImport: false` (karakter düzenleyici — kullanıcı kuralı "karakteri yalnızca dünya içinden import edebiliriz") doğrudan `IconButton` döndürür, `iconSize: 18` + `visualDensity: compact` ile yanındaki geri/ileri düğmelerinin ölçüsünde.
- **İçe aktarma seçili öğeden bağımsız.** Dosyanın manifest'i türü zaten söylüyor; hangi sekmeden açılırsa açılsın çalışır ve `result.ref.type`'a göre doğru listeyi tazeler. Dışa aktarma ise seçim ister — seçim yoksa menü açılır ama o madde kapalıdır.
- Dışa aktarma her seferinde konum sorar. Masaüstünde önce diyalog, sonra doğrudan seçilen yola yazılır; mobilde (`saveFile` baytları istiyor) önce geçici dosyaya yazılır, sonra diyalog baytları seçilen konuma kaydeder ve geçici dosya silinir. Mobilde arşiv bir kez belleğe okunur.
- Arşiv `finally` içinde kapatılır (`ContentArchive.close`), hata yolunda da.
- **Overlay (Faz 9):** dışa aktarma `withLoading`, içe aktarma `LoadingTask` ile genel overlay'de — dosya seçimiyle son snackbar arasında medyalı dünyada saniyeler geçiyor ve kullanıcı bekliyor. İçe aktarmanın `end`'i `finally`'de, hata yolunda overlay açık kalmasın.

## Notes
- Test: `test/presentation/content_archive_menu_test.dart` — tetikleyicinin `OutlinedButton` olduğunu (yani görünümü temadan aldığını) iki temada bağlar, tek eylemli hâlin `IconButton` olduğunu ve seçim yokken dışa aktarmanın kapalı geldiğini doğrular. Yükseklik eşitliği tek başına ayırt etmiyor: ölçüldü, eski `IconButton` da 48 px idi (Material'ın asgari dokunma hedefi).
