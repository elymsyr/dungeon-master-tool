# Tanıtım Videosu — Kurulum ve Çekim Rehberi (Windows)

Ne çekileceği: [CEKIM-LISTESI.md](CEKIM-LISTESI.md). Linux karşılığı: [KURULUM-VE-CEKIM.md](KURULUM-VE-CEKIM.md).
Bu dosya listedeki "Uygulama" ve "OBS" bölümlerinin yerine geçer.

> **Durum (2026-11-30):** Windows'ta **hiçbir adım denenmedi**. Sondaki listeyi ilk denemede kapat ve bu dosyayı güncelle.

## 0. Yöntem

- Uygulama build edilmez; GitHub release'inden **Windows zip** indirilir. Flutter gerekmez.
- Claude mouse'u Python scriptiyle (yalnız standart kütüphane) oynatır, `ffmpeg` ekranı kaydeder. OBS yok.
- DM uygulaması `DM_DATA_ROOT` ile ayrı veri klasöründe açılır. Oyuncu uygulaması **ayrı bir Windows kullanıcısıyla** açılır, çünkü oturum ve ayarlar `%APPDATA%\com.elymsyr\` altında tutulur ve aynı kullanıcıdaki iki pencere bunu paylaşır.

## 1. Senin yapacakların

1. Ekran: tek monitör, **1920×1080**, ölçek **%100** (Ayarlar → Sistem → Ekran). Ölçek farklıysa telefon düzeni ve koordinatlar kayar.
2. Bildirimleri kapat (Rahatsız Etme), görev çubuğunu otomatik gizle, masaüstünü temizle.
3. PowerShell'de araçlar:
   ```powershell
   winget install Git.Git GitHub.cli Python.Python.3.12 Gyan.FFmpeg
   gh auth login
   ```
4. Claude Code kur, repoyu klonla (bu rehber ve Aegis zip'i repoda olmalı).
5. Uygulama bu bilgisayarda daha önce kullanıldıysa, **kapalıyken** ayarları yedekle:
   ```powershell
   if (Test-Path "$env:APPDATA\com.elymsyr") { Copy-Item "$env:APPDATA\com.elymsyr" C:\dmt-promo\yedek-appdata -Recurse }
   ```
6. Oyuncu için Windows kullanıcısı (yönetici PowerShell, şifreyi sen belirle):
   ```powershell
   net user dmplayer * /add
   ```
7. Repo klasöründe `claude` başlat:
   > docs/promo-video/KURULUM-VE-CEKIM-WINDOWS.md'ye göre tanıtım videosunu çekelim
8. Tüm şifreleri kendin gir. Uygulamaya **e-posta + şifre** ile giriş yap.

Gerekli hesaplar: `dm_demo`, `player_demo` ve Aegis'i kurmak için admin hesabın.

## 2. İndirme ve açma (Claude)

Sürüm seç: `gh release list --limit 5`. İlk plan: `stable-v20.0.0-rc.1`.

```powershell
New-Item -ItemType Directory -Force C:\dmt-promo\app, C:\dmt-promo\klip, C:\dmt-promo\secilen
gh release download stable-v20.0.0-rc.1 -p DungeonMasterTool-Windows.zip -D C:\dmt-promo
Expand-Archive C:\dmt-promo\DungeonMasterTool-Windows.zip -DestinationPath C:\dmt-promo\app
```

DM'i aç:

```powershell
$env:DM_DATA_ROOT = "C:\dmt-promo\dm-data"
Start-Process C:\dmt-promo\app\dungeon_master_tool.exe
```

Oyuncuyu aç (şifreyi **sen** yazarsın; verisi `dmplayer` profilinde kalır):

```powershell
runas /user:dmplayer "C:\dmt-promo\app\dungeon_master_tool.exe"
```

SmartScreen uyarısı çıkarsa kararı sen verirsin (dosya imzasız olabilir).

## 3. Yardımcı script: `C:\dmt-promo\cek.py`

```python
import ctypes, os, subprocess, threading, time
from ctypes import wintypes

u = ctypes.windll.user32
ctypes.windll.shcore.SetProcessDpiAwareness(2)  # koordinatlar gerçek piksel olsun
EKRAN = (1920, 1080)

# --- pencere ---
def pencereler(baslik="Dungeon Master Tool"):
    """[(hwnd, pid, baslik)] : hangisi oyuncu, pid'den ayırt edilir."""
    bulunan = []
    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def her(h, _):
        t = ctypes.create_unicode_buffer(256)
        u.GetWindowTextW(h, t, 256)
        if u.IsWindowVisible(h) and baslik in t.value:
            pid = wintypes.DWORD()
            u.GetWindowThreadProcessId(h, ctypes.byref(pid))
            bulunan.append((h, pid.value, t.value))
        return True
    u.EnumWindows(her, 0)
    return bulunan

def alan(h):
    """Pencerenin iç alanı (x, y, w, h), ekran koordinatında."""
    r, p = wintypes.RECT(), wintypes.POINT(0, 0)
    u.GetClientRect(h, ctypes.byref(r))
    u.ClientToScreen(h, ctypes.byref(p))
    return p.x, p.y, r.right, r.bottom

def pencere(h, x, y, w, g):
    """İç alanı w×g olacak şekilde yerleştirir."""
    u.ShowWindow(h, 9)
    u.MoveWindow(h, x, y, w, g, True)
    _, _, iw, ig = alan(h)
    u.MoveWindow(h, x, y, 2 * w - iw, 2 * g - ig, True)
    u.SetForegroundWindow(h)

def tam_ekran(h):
    stil = u.GetWindowLongW(h, -16) & ~0x00CF0000  # başlık çubuğu ve kenarlıklar
    u.SetWindowLongW(h, -16, stil)
    u.SetWindowPos(h, 0, 0, 0, *EKRAN, 0x0060)
    u.SetForegroundWindow(h)

# --- kayıt ---
def _kodlayici():
    adaylar = [
        ["h264_nvenc", "-preset", "p5", "-rc", "constqp", "-qp", "17"],
        ["h264_amf", "-rc", "cqp", "-qp_i", "17", "-qp_p", "17"],
        ["h264_qsv", "-global_quality", "17"],
    ]
    for a in adaylar:
        dene = ["ffmpeg", "-loglevel", "quiet", "-f", "lavfi", "-i",
                "testsrc2=size=1280x720", "-t", "1", "-c:v", *a, "-f", "null", "-"]
        if subprocess.run(dene).returncode == 0:
            return a
    return ["libx264", "-preset", "veryfast", "-crf", "17"]

def _grab(bolge, imlec):
    # ddagrab: gdigrab 1080p'de ~44 fps'te kalıyordu. output_idx=0 = ana ekran.
    x, y, w, g = bolge
    return ["-filter_complex",
            f"ddagrab=output_idx=0:framerate=60:draw_mouse={int(imlec)}"
            f":offset_x={x}:offset_y={y}:video_size={w - w % 2}x{g - g % 2}"
            ",hwdownload,format=bgra"]

def ekran(dosya):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", *_grab((0, 0, *EKRAN), True),
                    "-frames:v", "1", dosya], check=True)

class kayit:
    """with kayit("x.mkv"): ...   Var olan dosyanın üstüne yazmaz.
    imlec=True: ddagrab imlecin yanına beyaz kare çizdiği için imleç kayda alınmaz;
    konumu 120 Hz'de tutulur, çıkışta imlec.png (cek.py'nin yanında) bindirilir."""
    OFSET = 0.3  # s; -progress kodlayıcının ~0.3 s gerisinde. İmleç geride kalırsa artır, önde giderse azalt

    def __init__(self, dosya, bolge=(0, 0, *EKRAN), imlec=True):
        if os.path.exists(dosya):
            raise FileExistsError(dosya)
        self.dosya, self.bolge, self.imlec = dosya, bolge, imlec
        self.ham = dosya + ".ham.mkv" if imlec else dosya
        self.komut = ["ffmpeg", "-loglevel", "error", "-n", "-progress", "pipe:1",
                      *_grab(bolge, False), "-c:v", *_kodlayici(), "-pix_fmt", "yuv420p", self.ham]

    def _ilerleme(self):
        # ilk out_time'dan videonun 0. saniyesinin duvar saatini bul
        for satir in self.p.stdout:
            if self.t0 is None and satir.startswith(b"out_time_us="):
                us = int(satir.split(b"=")[1]) if satir[12:].strip().isdigit() else 0
                if us > 0:
                    self.t0 = time.perf_counter() - us / 1e6

    def _izle(self):
        while not self.dur:
            self.izler.append((time.perf_counter(), *konum()))
            time.sleep(1 / 120)

    def __enter__(self):
        self.t0, self.dur, self.izler = None, False, []
        self.p = subprocess.Popen(self.komut, stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        self.th = [threading.Thread(target=f, daemon=True) for f in (self._ilerleme, self._izle)]
        for t in self.th:
            t.start()
        time.sleep(2)
        if self.p.poll() is not None:
            raise RuntimeError("ffmpeg başlamadı")

    def __exit__(self, *_):
        time.sleep(2)
        self.p.stdin.write(b"q")
        self.p.stdin.close()
        self.p.wait()
        self.dur = True
        for t in self.th:
            t.join()
        if self.imlec:
            self._bindir()

    def _bindir(self):
        bx, by = self.bolge[:2]
        klasor, ad = os.path.split(os.path.abspath(self.dosya))
        komutlar, son = [], None
        for t, x, y in self.izler:
            if (x, y) != son:
                son = (x, y)
                komutlar.append(f"{max(0, t - self.t0 + self.OFSET):.4f} overlay x {x - bx}, overlay y {y - by};")
        with open(os.path.join(klasor, ad + ".imlec.txt"), "w") as f:
            f.write("\n".join(komutlar))
        png = os.path.join(os.path.dirname(os.path.abspath(__file__)), "imlec.png")
        subprocess.run(["ffmpeg", "-loglevel", "error", "-n", "-i", ad + ".ham.mkv", "-i", png,
                        "-filter_complex", f"[0]sendcmd=f={ad}.imlec.txt[v];[v][1]overlay",
                        "-c:v", *_kodlayici(), "-pix_fmt", "yuv420p", ad], cwd=klasor, check=True)
        os.remove(os.path.join(klasor, ad + ".ham.mkv"))
        os.remove(os.path.join(klasor, ad + ".imlec.txt"))

# --- mouse ve klavye ---
def _fare(bayrak, x=0, y=0, veri=0):
    u.mouse_event(bayrak, x, y, veri, 0)

def konum():
    p = wintypes.POINT()
    u.GetCursorPos(ctypes.byref(p))
    return p.x, p.y

def _git(x, y):
    # mouse_event'in mutlak koordinatı çift monitörde ~%1 kayıyordu; SetCursorPos piksel.
    u.SetCursorPos(round(x), round(y))

def kaydir_git(x, y, adim=60):
    """Yumuşak (ease-in-out) mouse hareketi."""
    sx, sy = konum()
    for i in range(1, adim + 1):
        t = i / adim
        k = t * t * (3 - 2 * t)
        _git(sx + (x - sx) * k, sy + (y - sy) * k)
        time.sleep(0.012)

def tikla(x, y, sag=False):
    kaydir_git(x, y)
    time.sleep(0.5)
    _fare(0x0008 if sag else 0x0002)
    _fare(0x0010 if sag else 0x0004)

def surukle(x1, y1, x2, y2):
    kaydir_git(x1, y1)
    time.sleep(0.5)
    _fare(0x0002)
    try:
        kaydir_git(x2, y2, 90)
    finally:
        _fare(0x0004)

def asagi(n=10):
    for _ in range(n):
        _fare(0x0800, veri=-120)
        time.sleep(0.25)

class _MI(ctypes.Structure):
    _fields_ = [("dx", wintypes.LONG), ("dy", wintypes.LONG), ("mouseData", wintypes.DWORD),
                ("dwFlags", wintypes.DWORD), ("time", wintypes.DWORD), ("extra", ctypes.c_size_t)]

class _KI(ctypes.Structure):
    _fields_ = [("wVk", wintypes.WORD), ("wScan", wintypes.WORD), ("dwFlags", wintypes.DWORD),
                ("time", wintypes.DWORD), ("extra", ctypes.c_size_t)]

class _U(ctypes.Union):
    _fields_ = [("mi", _MI), ("ki", _KI)]

class _INPUT(ctypes.Structure):
    _fields_ = [("type", wintypes.DWORD), ("u", _U)]

def yaz(metin):
    for c in metin:
        for bayrak in (0x0004, 0x0006):  # unicode bas, bırak
            i = _INPUT(1, _U(ki=_KI(0, ord(c), bayrak, 0, 0)))
            u.SendInput(1, ctypes.byref(i), ctypes.sizeof(i))
        time.sleep(0.09)
```

`kayit` imleci `cek.py`'nin yanındaki `imlec.png`'den çizer. Windows'un ok imlecinden bir kez üret:

```powershell
python -I -c "import struct; b=open(r'C:\Windows\Cursors\aero_arrow.cur','rb').read(); w,h,c,r,_,_,sz,off=struct.unpack_from('<BBBBHHII',b,6+16*4); open(r'C:\dmt-promo\imlec.ico','wb').write(struct.pack('<HHHBBBBHHII',0,1,1,w,h,c,r,1,32,sz,22)+b[off:off+sz])"
ffmpeg -i C:\dmt-promo\imlec.ico C:\dmt-promo\imlec.png
```

(5. giriş 32×32, ucu (0,0)'da.)

## 4. Demo verisi

Sıra ve uyarılar [Linux rehberinin 4. bölümüyle](KURULUM-VE-CEKIM.md#4-demo-verisi-claude-hazırlar-sen-kontrol-edersin) aynı. Farklar:

- `uygulama dm` → §2'deki DM komutu. `uygulama player` → §2'deki `runas` komutu.
- Admin için ayrı pencere açma: DM penceresinde admin hesabıyla gir → zip'i içe aktar → `.dmtz` dışa aktar → çıkış yap → `dm_demo` ile gir → `.dmtz` içe aktar.
- `free -m` yerine Görev Yöneticisi'nden belleğe bak.

## 5. Çekim

Her klibin adımları ve sahne notları [Linux rehberinin 5. bölümündeki](KURULUM-VE-CEKIM.md#5-çekim) gibi. Klip scriptleri `C:\dmt-promo\klip\<kod>.py`; `cek.py` yanında bulunsun diye `$env:PYTHONPATH = "C:\dmt-promo"` ayarla.

Örnek (koordinatlar uydurma):

```python
from cek import *

dm = pencereler()[0][0]      # tek pencere açıkken
tam_ekran(dm)
kaydir_git(960, 900)
with kayit(r"C:\dmt-promo\klip\01a_open.mkv"):
    tikla(420, 380)
    time.sleep(3)
```

| Tür | Pencere | Kayıt |
|---|---|---|
| D (masaüstü) | `tam_ekran(h)` | `kayit(dosya)` |
| P (telefon) | `pencere(h, 100, 40, 430, 930)` | `kayit(dosya, alan(h), imlec=False)` |
| 02 (projeksiyon) | DM solda, projeksiyon sağda (`pencere`) | tam ekran |
| 04 (DM + oyuncu) | DM `pencere(dm, 0, 40, 1470, 960)`, oyuncu `pencere(oy, 1480, 40, 430, 930)` | tam ekran |

Klip çekerken klavyeye ve mouse'a dokunma.

## 6. Çekim sonrası

```powershell
cd C:\dmt-promo
ffmpeg -i klip\03d_dice.mkv -c copy -n secilen\03d_dice.mp4
ffmpeg -i klip\03d_dice.mkv -vf "fps=1,scale=480:-1,tile=4x4" -frames:v 1 -n kontrol.png
```

1. Test için açılan online dünyayı offline'a al, uygulama pencerelerini kapat.
2. Yedek aldıysan geri yükle (demo ayarları `com.elymsyr-demo` adıyla durur):
   ```powershell
   Rename-Item "$env:APPDATA\com.elymsyr" com.elymsyr-demo
   Copy-Item C:\dmt-promo\yedek-appdata "$env:APPDATA\com.elymsyr" -Recurse
   ```
3. İşin bittiyse oyuncu kullanıcısını kaldır: `net user dmplayer /delete` (yönetici).
4. `C:\dmt-promo` içinde demo oturumları var; paylaşma, repoya koyma.

## Henüz doğrulanmadı

- [x] `cek.py` Windows'ta: `pencereler`, `tam_ekran`, `tikla`, `yaz` (Türkçe karakter dahil), `ekran`, `kayit` (ddagrab + NVENC, 60 fps) çalışıyor; `SetCursorPos` piksel tam (2026-12-01, RTX 4060 Laptop, tek 1080p ekran %100).
- [ ] **Release'te pencere 900×600'ün altına inmiyor** (`main.dart` `minimumSize`, 300×400 yalnız debug'da). P klipleri (430×930) masaüstünden çekilemez: Android APK telefonda açılıp `scrcpy --record` ile çekilecek (karar 2026-12-01).
- [x] ddagrab `draw_mouse=1` imlecin yanına beyaz kare çiziyor (imleç stilinden bağımsız). `kayit` artık imleci kaydetmiyor; konumu tutup `imlec.png`'yi sonradan bindiriyor. Gerçek imleçle yan yana kayıtta fark ≤1 kare (`OFSET = 0.3`, iki kayıtta aynı) (2026-12-01).
- [ ] Çekimden önce NVIDIA performans overlay'ini (Alt+R) kapat; sağ üstte kayda giriyor.
- [x] `runas` ile açılan oyuncu penceresi aynı masaüstünde görünüyor; `pencere` ile taşınıyor, `tikla`/`yaz` çalışıyor; ayrı oturumla (girişsiz) açılıyor (2026-12-01).
- [ ] `DM_DATA_ROOT` + ayar yedeği gerçek veriyi koruyor; `%APPDATA%\com.elymsyr` dışında kalıcı oturum verisi yok. (Veri `dm-data`'ya gidiyor, ama oturum paylaşılıyor: DM penceresi gerçek hesapla açıldı.)
- [ ] CEKIM-LISTESI.md'deki buton adları seçilen sürümle aynı.
