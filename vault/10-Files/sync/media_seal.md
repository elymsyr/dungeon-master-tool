---
type: file-note
domain: sync
path: flutter_app/lib/application/services/media_seal.dart
updated: 2027-01-01
---
# media_seal

Katılınan dünyadan inen medya diskte mühürlü (ChaCha20-Poly1305) durur.

## Inputs / Outputs
- `MediaSeal.instance()` — anahtar `flutter_secure_storage`'dan; kasa yoksa `{dataRoot}/.media_key`.
- `MediaSeal.readBytes(file)` — mühürlüyse açar, değilse olduğu gibi. Görseli bayt olarak okuyan her yer bunu kullanır.

## Key Logic
- Dosya: `DMTSEAL1` + anahtar kimliği + nonce + veri + MAC; ad düz baytların sha'sı.
- Mühür kararı: `assetServiceProvider` (`sealDownloads`) — açık dünyada rol `player` ise.
- `ContentStore.read` başka anahtarla mühürlenmiş dosyayı siler, yeniden indirilir.
- Mühürlü kopya buluta yüklenmez (`WorldMediaSync.plan`) ve `.dmtz`'ye girmez (`content_codec`).
- Ekran: `AssetRefImage` → `SealedFileImage`; projeksiyon / harita bayt okurken `readBytes`.
- Satırlar: `world_entities`, `package_entities`, `packages.state_json`, `world_packages.state_json` — `SealedText` converter okurken açar, DAO'lar yazarken yalnız katılınan dünyanın / oradan gelen paketin satırlarını mühürler (`data/database/joined_seal.dart`). Bu kolonlarda SQL ile içerik arayan kod yazma.
- Ham SQL yazanlar DAO'dan geçmez, kendisi mühürler: `CloudPullService.applySharedEntities` (`sealCardRow`).
- `sealJoinedContent` (`joinedContentSealProvider`; `StartupSyncGate` izler, katılınan dünya kümesi belli olunca koşar): güncellemeden önce inmiş içeriği yerinde mühürler, sonra VACUUM. Silmez; tek istisna anahtarı kaybolmuş satırlar (yalnız anahtar kalıcı yerinden geldiyse). Kendi kartlarımın kullandığı görsel açık kalır.

Up: [[Sync-and-Realtime]]
