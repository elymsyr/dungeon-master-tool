# Yeni sürüm çıkarma

Sırayla. Bir adım tutmazsa sonrakine geçme.

1. **Testler yeşil.** `behind-goblin` / `main`'e açılan her PR'da "Analyze &
   Test" kendiliğinden çalışır; kırmızıyken birleştirme.
2. **Sunucu eski uygulamayı bozmuyor.** Herkes aynı gün güncellemez: Supabase
   migration'ı ve Worker değişikliği yalnız ekleme yapar. Kolon/tablo silmek,
   yeniden adlandırmak ya da RPC imzasını değiştirmek eski sürümü kırar.
3. **Deneme paketi.** "Flutter Build and Release"i dalda elle çalıştır.
4. **Üstüne kurma denemesi (elle).** Yayındaki sürüm kurulu ve içinde dünya
   olan bir telefona yeni APK'yı **silmeden** kur. Dünyalar, karakterler,
   paketler, görseller ve ayarlar duruyor mu?
5. **Yayınla.** GitHub'da release oluştur. Testler yeniden çalışır; kırmızıysa
   paket derlenmez.
6. **Fikstür ekle.** Yayınlanan etiketin veritabanını
   [test/upgrade](../flutter_app/test/upgrade/README.md) altına ekle ki sonraki
   sürüm onunla sınansın.

Sürüm numarası: [VERSION-BUMP-GUIDE.md](VERSION-BUMP-GUIDE.md).
