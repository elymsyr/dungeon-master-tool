---
type: file-note
domain: multiplayer
path: flutter_app/lib/application/services/account_deletion_service.dart
layer: application
language: dart
status: stable
updated: 2026-12-02
tags: [file]
---

# `account_deletion_service.dart`

> [!abstract] Primary Purpose
> Kullanıcının kendi hesabını ve ona bağlı **tüm** veriyi tek eylemde silmesi (uygulama mağazalarının ve GDPR'ın istediği "hesabı sil" düğmesi). İki public fonksiyon: `deleteCloudAccountData(WidgetRef) → uid` (storage + R2 + RPC) ve `finishAccountDeletion(WidgetRef, uid)` (sign-out + yerel ağaç). Silinecek şeyin listesi burada tutulmaz — `auth.users` satırı düştüğünde public şema FK cascade'leri ile gider; bu dosya yalnızca **cascade'in ulaşamadığı** iki yeri (Supabase Storage objeleri, Cloudflare R2 objeleri) ve **yerel** ağacı elle temizler.

## Inputs / Outputs
**Inputs**
- `Supabase.instance.client` — `currentUser` + `currentSession.accessToken` (ikisi de yoksa `StateError`).
- `AppPaths.dataRoot`, `String.fromEnvironment('DMT_WORKER_URL')`.
- Provider'lar: [[user_session_provider]] (`deactivate`), [[auth_provider]] (`signOut`).

**Outputs**
- Supabase Storage: `avatars`, `post-images`, `shared-payloads`, `free-media` bucket'larında `{uid}/` klasörünün silinmesi (kullanıcının kendi owner-delete RLS'i ile).
- Worker `POST /admin/purge-user` (kendi JWT'si ile) → R2'de `{uid}/`. Dünya medyası (`worlds/`) hesap silinince worlds CASCADE → `world_media` → `r2_evict_queue` → cron yoluyla gider (099).
- RPC `delete_my_account()` → `auth.users` satırı.
- Yerel `dataRoot/users/{uid}/` ağacının **misafir köküne taşınması** (`GuestPromotionService.demoteAccountToGuest`) + oturum kapatma.

## Dependencies & Links
- Depends on: [[auth_provider]], [[user_session_provider]], [[worker]], [[rpc-reference]] (`delete_my_account`, migration **083** + **084** düzeltmesi).
- Used by: [[delete_account_dialog]] ← `profile_settings_screen.dart` (Profil Ayarları ekranının **en altındaki** danger zone; profil menüsünden açılır).
- Domain map: [[Multiplayer-and-Online]] · [[Backend-Infra]]

## Key Logic / Variables
- **Sıra sözleşmesi:** bulut objeleri → RPC → yerel ağacın devri → sign-out.
- **Yerel veri silinmez, geri verilir.** Ürün kararı: hesabını silen kullanıcı aynı cihazda misafir olarak kaldığı yerden devam edebilmeli. Diskteki dünyalar onun kendi makinesinde; silinen şey hesap ve bulut tarafı. Devrin tersi [[guest_promotion_service]] `demoteAccountToGuest` içinde. Sıra kritik: `deactivate()` misafir köküne dönerken yeni bir DB açıyor, o yüzden taşıma ondan **önce** ve DB kapalıyken bitmeli.
- **Neden iki fonksiyon:** `signOut` hub listener'ı üzerinden landing'e navigate ediyor. Tek fonksiyon olduğunda çağıranın ilerleme dialog'u o sırada hâlâ açıktı ve dispose edilen Navigator'da pop edilince `!_debugLocked` assert'i düşüyordu. Dialog artık iki çağrının **arasında** kapanıyor. Hesap satırı düştükten sonra kullanıcının JWT'si ile yapılabilecek hiçbir temizlik kalmaz; storage/R2 sonraya bırakılırsa sahipsiz kalır.
- 1–3 arasındaki hata **yukarı fırlar** (dialog snackbar'da gösterir, kullanıcı tekrar dener — hiçbiri kısmi silme bırakmaz: obje silme idempotent, RPC hiç çalışmamıştır). 4'teki yerel silme hatası **yutulur** — hesap zaten yok.
- **DB önce kapatılır:** `deactivate()` `activeUserIdProvider`'ı null'a çeker, `appDatabaseProvider` yeniden kurulurken eski `AppDatabase` kapanır; ancak ondan sonra `users/{uid}` dizini silinebilir (Windows açık dosyayı sildirmez). `signOut` sonrası hub listener'ının tekrar çağırdığı `deactivate` zararsız/idempotent.
- Bucket taraması **recursive + sayfalı**: ilk hâli tek seviye tarıyordu ve `shared-payloads` içindeki marketplace payload'larını (`{uid}/listings/{id}.json.gz`) hiç görmüyordu — `list` klasörü `id == null` bir girdi olarak döndürüyor, `remove` ona dokunmuyor, objeler sahipsiz kalıyordu. `_purgeStorageFolder` klasörleri ayırt edip içine iniyor.
- **Sayfalama (güvenlik düzeltmesi):** `SearchOptions.limit` varsayılanı **100** (`storage_client/types.dart`) ve `list()` onu gövdeye koyuyor — belirtilmediği sürece 100'den fazlası hiç listelenmiyor, dolayısıyla hiç silinmiyor ve **hata da alınmıyordu**. Hesap satırı düştükten sonra o objelerin owner-scoped RLS'i artık hiçbir JWT ile eşleşmediği için kalıcı olarak erişilemez hâle geliyorlardı. Artık `limit: 1000` ve "her turda baştan oku, dosya kalmayana kadar sil" döngüsü (sildikçe offset kaydığı için offset'le sayfalanamaz; klasörler sanal, altları boşalınca listeden düşer). `_storageMaxPasses` aşılırsa sessiz döngü değil `StateError`.
- **Eksik silme artık sesli:** `remove()` yalnız gerçekten sildiklerini döner — RLS bir objeyi engellerse 200 + eksik liste gelir, exception gelmez. Dönen sayı istenenden azsa `StateError`.
- **Boş `DMT_WORKER_URL` artık hata:** eskiden sessiz `return`'dü ("offline build, R2 kullanılmıyor"). Buraya gelindiğinde `SupabaseConfig.isConfigured` zaten true, yani bu online bir build ve tek eksik define; aynı hesap daha önce worker URL'li bir build'den (CI release) obje yüklemiş olabilir. Sessizce atlanırsa `delete_my_account()` çalıştıktan sonra o objeler **kalıcı olarak** yetim kalır — `/admin/purge-user`'ın kullanıcı yolu `sub == user_id` istiyor ve o `sub` için artık token üretilemez.
- **İlanlar cascade'e bırakılmıyor (085):** `marketplace_listings` satırları RPC içinde açıkça siliniyor — kâğıt üzerindeki `listings → profiles → auth.users` cascade zincirine rağmen ilan kartları hesap silindikten sonra listede duruyordu.
- **RPC'nin dönüş değeri kontrol edilir:** `delete_my_account()` `auth.uid()` NULL iken sessizce `FALSE` döner. Yutulduğunda hiçbir şey silinmemişken kullanıcı hesabını silinmiş sanıyordu; artık `StateError` ile hata olarak yüzeye çıkar.
- **Karakterlerin sahipliği DB kapanmadan düşürülür** ([[guest_promotion_service]] `releaseAccountCharacters`): hub'ın karakter sekmesi own-only, silinmiş bir uid'e ait satır misafirde hiçbir ekranda görünmüyordu ("world ve package kaldı ama karakterler gitti"). `claimGuestCharacters`'ın simetriği. Aynı pencerede `restoreGuestPaths` de koşar: terfide hesap köküne çevrilen mutlak medya yolları misafir köküne geri yazılır, yoksa taşınan dosyalar yerinde dururken portre/harita yolları silinmiş `users/{uid}/...` ağacını gösterir.
- `DMT_WORKER_URL` derlenmemişse R2 adımı atlanır (o build zaten R2 kullanmıyor).

### Cascade varsayımının iki istisnası (084, gerçek hesapla test)
083'ün "her şey CASCADE" varsayımı iki kolonda yanlıştı — ikisi de **SET NULL** ve ikisi de NULL'ı kabul etmeyen bir kural altında. `world_characters.owner_id` SET NULL olunca dünyasız karakter `(NULL, NULL)`'a düşüp `chk_world_chars_not_both_null`'ı deviriyor (`23514` — ilk gerçek silme denemesi tam burada durdu); `admin_audit_log.admin_id` ise NOT NULL olduğu için admin bir hesapta `23502` verirdi. İkisi de RPC içinde **silinerek** çözüldü; kolon tanımlarına dokunulmadı, çünkü SET NULL davranışı ("karakter serbest bırakıldı", "admin kaydı anonimleşti") başka akışlarda doğru.

## Notes
- Ban ile ilişkisi: `banned_users` satırı da cascade ile gider, yani banlı kullanıcı hesabını silip yeniden kayıt olabilir — 114'ten beri ancak elindeki access token geçerliyken (≤ 1 sa), çünkü ban Auth'ta da işliyor ve giriş yapamıyor. Ban e-posta değil `user_id` bazlı olduğu için bu mevcut durumun devamı; 083 başlığında not düşüldü.
- Onay tek dialog, yazarak doğrulama yok — ürün kararı: "tek tuş yeterli".
