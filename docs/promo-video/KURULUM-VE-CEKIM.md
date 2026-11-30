# Tanıtım Videosu — Kurulum ve Çekim Rehberi (bu Linux makinesi)

Ne çekileceği: [CEKIM-LISTESI.md](CEKIM-LISTESI.md) (klip kodları, aksiyonlar, süreler, klip kuralları).
Bu dosya **nasıl** çekileceğini anlatır. Listedeki "Uygulama" ve "OBS" bölümlerinin yerine geçer.

> **Durum (2026-11-30):** henüz hiçbir klip çekilmedi. Sınanan tek şey GPU ile kodlama (sahte görüntüyle).
> Sondaki "Henüz doğrulanmadı" listesini ilk denemede kapat ve bu dosyayı güncelle.

## 0. Yöntem

- Uygulama build edilmez; GitHub release'inden hazır **Linux zip** indirilir (RAM için).
- Claude mouse'u `xdotool` ile oynatır, `ffmpeg` ekranı GTX 1650 ile (`h264_nvenc`) 1080p60 kaydeder. OBS yok.
- Xorg oturumu şart: Wayland'da bu iki araç ekrana erişemez.
- Demo uygulaması ayrı klasörlerde çalışır; gerçek verilere dokunmaz.

Makine: Ryzen 5 3550H, GTX 1650, ~6 GB RAM, 1920×1080, Ubuntu GNOME.

## 1. Senin yapacakların

1. Çıkış yap → giriş ekranında kullanıcını seç → sağ alttaki dişli → **Ubuntu on Xorg**.
2. `sudo apt install xdotool wmctrl`
3. Tarayıcıyı ve VS Code'u kapat. Bildirimleri kapat ("Rahatsız Etmeyin").
4. Terminalde repo klasöründe `claude` başlat ve şunu yaz:
   > docs/promo-video/KURULUM-VE-CEKIM.md'ye göre tanıtım videosunu çekelim
5. İstendiğinde şifreleri kendin gir. **E-posta + şifre ile giriş yap** (Google/GitHub girişi tarayıcı açar, ayrı klasörde çalışacağı sınanmadı).

Gerekli hesaplar: `dm_demo`, `player_demo` ve Aegis'i kurmak için senin admin hesabın.

## 2. İndirme (Claude)

Sürüm seç: `gh release list --limit 5`. İlk plan: `stable-v20.0.0-rc.1` (pre-release; "Latest" görünen 19.1.1'dir).

```bash
export DEMO=~/dmt-promo
mkdir -p "$DEMO"/{app,klip,secilen}
gh release download stable-v20.0.0-rc.1 -p DungeonMasterTool-Linux.zip -D "$DEMO/app"
unzip -q "$DEMO/app/DungeonMasterTool-Linux.zip" -d "$DEMO/app"   # → app/bundle/dungeon_master_tool
```

## 3. Yardımcı fonksiyonlar

Bunları `$DEMO/cek.sh` dosyasına koy, her komuttan önce `source` et.

```bash
export DEMO=~/dmt-promo

# uygulama dm|player|admin : her rol kendi HOME'u ve veri köküyle açılır
uygulama() {
  local h=$DEMO/$1; mkdir -p "$h"
  env -u XDG_DATA_HOME -u XDG_CONFIG_HOME -u XDG_CACHE_HOME \
    XAUTHORITY="${XAUTHORITY:-$HOME/.Xauthority}" HOME="$h" DM_DATA_ROOT="$h/data" \
    "$DEMO/app/bundle/dungeon_master_tool" >"$h/app.log" 2>&1 &
  echo "$1 pid=$!"
}

# pencere PID X Y W H   |   tam_ekran PID
pid_pencere() { wmctrl -lp | awk -v p="$1" '$3==p{print $1; exit}'; }
pencere() {
  local id; id=$(pid_pencere "$1")
  wmctrl -i -r "$id" -b remove,maximized_vert,maximized_horz
  wmctrl -i -r "$id" -e "0,$2,$3,$4,$5"
}
tam_ekran() { wmctrl -i -r "$(pid_pencere "$1")" -b add,fullscreen; }

# ekran goruntu.png : koordinat bulmak için
ekran() { ffmpeg -loglevel error -y -f x11grab -video_size 1920x1080 -i "$DISPLAY" -frames:v 1 "$1"; }

# kayit_basla dosya.mkv [GxY] [x,y] [imleç 1|0]  — var olan dosyanın üstüne yazmaz
kayit_basla() {
  ffmpeg -loglevel error -n -f x11grab -framerate 60 -draw_mouse "${4:-1}" \
    -video_size "${2:-1920x1080}" -i "$DISPLAY+${3:-0,0}" \
    -c:v h264_nvenc -preset p5 -rc constqp -qp 17 -pix_fmt yuv420p "$1" </dev/null &
  KAYIT=$!
  sleep 2
}
kayit_bitir() { sleep 2; kill -INT "$KAYIT"; wait "$KAYIT"; }

# kaydir_git X Y [adım] : yumuşak (ease-in-out) mouse hareketi
kaydir_git() {
  local X Y SCREEN WINDOW; eval "$(xdotool getmouselocation --shell)"
  local sx=$X sy=$Y n=${3:-60} i k
  for ((i = 1; i <= n; i++)); do
    k=$((i * 1000 / n)); k=$((k * k * (3000 - 2 * k) / 1000000))
    xdotool mousemove $((sx + ($1 - sx) * k / 1000)) $((sy + ($2 - sy) * k / 1000))
    sleep 0.012
  done
}
tikla()     { kaydir_git "$1" "$2"; sleep 0.5; xdotool click 1; }
sag_tikla() { kaydir_git "$1" "$2"; sleep 0.5; xdotool click 3; }
surukle()   { kaydir_git "$1" "$2"; sleep 0.5; xdotool mousedown 1; kaydir_git "$3" "$4" 90; xdotool mouseup 1; }
asagi()     { local i; for ((i = 0; i < ${1:-10}; i++)); do xdotool click 5; sleep 0.25; done; }
yaz()       { xdotool type --delay 90 -- "$1"; }
```

## 4. Demo verisi (Claude hazırlar, sen kontrol edersin)

Bazı sahneler **bir kez olur**; hazırlık sırasında kaydedilmeli. Sıra:

1. **RAM:** `free -m`. Bir pencere açtıktan sonra `ps -o rss= -p <pid>` ile gerçek tüketimi ölç. Tahmin: iki pencere + kayıt 1–1,4 GB.
2. **08a'yı çek** (`uygulama dm`, henüz giriş yapılmamışken).
3. **Aegis EN'i kur.** "Import world zip" yalnız admin panelinde. `uygulama admin` → admin hesabıyla gir → zip'i içe aktar (`flutter_app/assets/worlds/aegis-en/aegis-act1-en.zip`) → **Transfer → Export to file (.dmtz)** → `$DEMO` içine kaydet → pencereyi kapat.
4. `uygulama dm` → `dm_demo` ile gir → `.dmtz` dosyasını içe aktar. Dil **English**, koyu tema, sabit zar teması.
5. Black Sail battlemap'i: 3–4 oyuncu tokenı, 2–3 Orc Warrior, 1 Orc Captain, güvertede sis.
6. Free Template: bir şablon + o şablondan bir kart.
7. **08b'yi çek** (Multiplayer On, davet kodu).
8. `uygulama player` → `player_demo` ile gir → **08c'yi çek** (Join World) → DM isteği kabul eder → oyuncu karakter oluşturur (**09e** bu sırada çekilebilir).
9. Marketplace'te indirilecek, bize ait zararsız bir öğe olduğundan emin ol (05b).
10. Soundpad'de çalacak bir ambiyans ve 09d için telif sorunu olmayan bir PDF hazırla.

Ekranda gerçek isim, e-posta, mesaj kalmasın. Spoiler: Secrets / DM Notes açık kart çekme (Duran, Silverwater, Hidden Harbor güvenli seçimler).

## 5. Çekim

### Her klip

1. Ekranı başlangıç durumuna getir, `ekran` ile görüntü al, koordinatları bul.
2. Klip scriptini yaz: `$DEMO/klip/<kod>.sh` (tekrar çekim aynı scriptle yapılır).
3. Önce **kayıtsız** bir kez çalıştır, son ekranı kontrol et, başlangıca dön.
4. Kayıtlı çalıştır → videodan birkaç kare al, kontrol et → son onay senin.

Örnek (koordinatlar uydurma):

```bash
source ~/dmt-promo/cek.sh
xdotool mousemove 960 900
kayit_basla "$DEMO/klip/01a_open.mkv"
tikla 420 380
sleep 3
kayit_bitir
```

Klip çekerken klavyeye ve mouse'a dokunma.

### Pencere düzeni

| Tür | Pencere | Kayıt |
|---|---|---|
| D (masaüstü) | `tam_ekran PID` | `kayit_basla dosya` |
| P (telefon) | `pencere PID 100 60 430 930` | `kayit_basla dosya 430x930 100,60 0` (konumu `ekran` ile doğrula) |
| 02 (projeksiyon) | DM solda, projeksiyon penceresi sağda | tam ekran |
| 04 (DM + oyuncu) | DM `pencere PID 0 40 1470 1000`, oyuncu `pencere PID 1480 60 430 930` | tam ekran |

### Sahne notları

| Sahne | Not |
|---|---|
| 02d | Gerçek masa çekimi, telefonla **sen** |
| 03d | 3 ayrı atış, her biri ayrı dosya |
| 04 | Dünya online ve oyuncu kabul edilmiş olmalı (adım 4.7–4.8) |
| 05b | Tekrar çekim için indirilen paketi sil |
| 05c | **Publish'e basma**, butonda dur |
| 06a | Tekrar çekim için eklenen alanı kaldır |
| 07b | Tekrar çekim için içe aktarılan dünyayı sil |
| 08b | Tekrar çekim için dünyayı offline'a al; oyuncu üyeliği etkilenebilir, 04'ten önce bitir |
| 08c | Tekrar çekim için oyuncunun üyeliğini kaldır |
| 08d, 10 | Çekim yok, kurguda grafik |

## 6. Çekim sonrası

```bash
cd ~/dmt-promo
ffmpeg -i klip/03d_dice.mkv -c copy -n secilen/03d_dice.mp4                 # seçilen çekimi MP4'e al
ffmpeg -i klip/03d_dice.mkv -vf "fps=1,scale=480:-1,tile=4x4" -frames:v 1 -n kontrol.png   # kare kontrolü
```

- Kontrol: 01–09 arası 33 klip (02d opsiyonel).
- Test için açılan online dünyayı offline'a al.
- `~/dmt-promo` tekrar çekim için durabilir (demo oturumları içinde; paylaşma, repoya koyma).
- Normal Ubuntu (Wayland) oturumuna dön.

## 7. Tekrar çekerken

Sürüm etiketini güncelle, listedeki buton adlarını yeni sürümle karşılaştır, koordinatları baştan bul (arayüz değiştiyse eski klip scriptleri yanlış yere tıklar).

## Henüz doğrulanmadı

- [ ] Release zip'i bu makinede açılıyor (eksik sistem kütüphanesi olabilir; `app.log`'a bak).
- [ ] Ayrı `HOME` + `DM_DATA_ROOT` iki hesabı ve gerçek veriyi tamamen ayırıyor.
- [ ] `tam_ekran` GNOME üst çubuğunu ve uygulama başlık çubuğunu gizliyor.
- [ ] Pencere 430×930'a daralıyor ve telefon düzenine geçiyor.
- [ ] `cek.sh` fonksiyonları gerçek ekranda (hiç çalıştırılmadı).
- [ ] 60 fps kayıt uygulama açıkken takılmıyor, RAM yetiyor. Yetmezse 04'ün oyuncu tarafı telefondan.
- [ ] CEKIM-LISTESI.md'deki buton adları seçilen sürümle aynı.
