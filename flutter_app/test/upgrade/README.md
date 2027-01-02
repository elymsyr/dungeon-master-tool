# Güncelleme güvenliği

Yeni sürüm, kullanıcının telefonundaki/bilgisayarındaki veriyi aynen açmak
zorunda. İki test bunu tutuyor:

- `database_upgrade_test.dart` — `fixtures/*.sql` içindeki her veritabanını
  (yayınlanmış sürümlerin yazdığı haliyle, her tablonun her kolonu dolu) bu
  ağaçtaki kodla açar; tek satır ya da kolon kaybolursa ya da okunamazsa
  kırılır. Şema değişip `schemaVersion` + `onUpgrade` unutulursa da kırılır.
- `app_identity_test.dart` — uygulama kimlikleri ve veri klasörü adı. Bunlardan
  biri değişirse güncelleme ayrı bir uygulama gibi kurulur ya da eski veriyi
  bulamaz.

## Her yayından sonra

Yayınlanan etiketin veritabanını fikstür olarak ekle:

```bash
git worktree add /tmp/rel stable-vX.Y.Z
cp flutter_app/test/upgrade/generate_fixture.dart.txt /tmp/rel/flutter_app/test/zz_gen_fixture_test.dart
cd /tmp/rel/flutter_app
flutter pub get && dart run build_runner build --delete-conflicting-outputs
FIXTURE_TAG=stable-vX.Y.Z FIXTURE_OUT=<repo>/flutter_app/test/upgrade/fixtures/vX.Y.Z.sql \
  flutter test test/zz_gen_fixture_test.dart
```

Eski fikstürler silinmez: herkes her sürümü kurmuyor.
