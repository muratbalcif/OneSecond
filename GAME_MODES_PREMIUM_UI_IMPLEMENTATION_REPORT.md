# Oyun Modları, Mod Detayı ve Duraklatma — Premium Arayüz Uygulama Raporu (OS-39)

Tarih: 2026-12-05. Godot 4, macOS. Deploy yapılmadı, commit yapılmadı. Backend değişikliği yok ve gerekmiyor.

## 1. Özet

Üç ekran paylaşılan referansa göre yeniden tasarlandı:

1. **Duraklatma (Pause):** tam ekran karartma, taşan duraklatma rozeti, skor/süre kartı, mint "Devam Et", Yeniden
   Başlat / Ana Menü (onaylı), Ses / Titreşim satırları, 3-2-1 devam geri sayımı.
2. **Oyun Modları listesi:** yuvarlak geri butonu, ortalı başlık, mod başına neon kart (ikon, açıklama, gerçek rekor
   ya da "Pratik", vurgu renginde ok). Alt menüde Ana Sayfa sekmesi aktif.
3. **Mod Detayı:** modun kendi süzülen hero görseli, başlık, üç kural kartı, "Tur Süresi" seçici, gerçek
   istatistikler (En İyi Skor / Oyunlar / Ortalama Skor), 64 px mint "Oyna". "Change Mode" butonu ve alt menü kaldırıldı.

Oyun akışı, kayıt formatı, rekor anahtarları, rekabetçi modlar ve ödeme/reklam sistemlerine dokunulmadı.

## 2. Değişen ve eklenen dosyalar

| Dosya | Değişiklik |
|---|---|
| `ui/design_system/arena_premium_theme.gd` | OS-39 paleti (`GM_*`), tipografi ölçeği (`GM_TYPE`), boşluk/radius token'ları, mod vurgu çiftleri, `gm_texture/gm_card/gm_mint_button/gm_secondary_button` |
| `ui/components/game_modes/game_modes_kit.gd` | **Yeni.** Neon arka plan, yuvarlak geri butonu, mint birincil ve gri ikincil buton, kural kartı, giriş animasyonu |
| `ui/components/game_modes/premium_game_mode_card.gd` | **Yeni.** `PremiumGameModeCard` (modeId, title, description, iconTexture, accent, secondaryAccent, bestScore, supportsRecord, isPractice, pressedCallback) |
| `ui/components/game_modes/premium_mode_hero.gd` | **Yeni.** Süzülme animasyonlu hero (azaltılmış harekette sabit) |
| `ui/components/game_modes/premium_duration_selector.gd` | **Yeni.** `DurationSelector` alt sınıfı (mantık ve sinyaller aynı), Extreme için sabit "1 sn" çipi |
| `ui/components/game_modes/premium_statistics_panel.gd` | **Yeni.** Üç sütunlu istatistik kartı, ortalama = başarılı tur / koşu |
| `ui/components/game_modes/premium_toggle_row.gd` | **Yeni.** İkon + etiket + mint anahtar; satırın tamamı dokunma alanı |
| `ui/components/pause_overlay.gd` | Yeniden yazıldı. Genel API korundu (`resume_button`, `restart_button`, `menu_button`, `confirm_button`, `cancel_button`, sinyaller, `present`, `has_confirmation`, `cancel_confirmation`). Eklenen: geri sayım, `is_counting`, `cancel_countdown`, `sound_row`, `haptics_row` |
| `ui/mode_selection_screen.gd` | Yeniden yazıldı (`ModeGrid`, tek sütun korunarak) |
| `ui/mode_configuration_screen.gd` | Yeniden yazıldı. Yapılandırma, doğrulama, kategori ve pratik seviyesi mantığı aynen taşındı. Oyna çift dokunmaya karşı korumalı |
| `ui/gameplay_screen.gd` | Modal artık sadece arena alanına değil tüm ekrana ekleniyor. Alt başlık (mod · seviye) veriliyor. Geri tuşu geri sayımı iptal ediyor |
| `ui/safe_screen.gd` | Mod Detayı'nda alt menü gizli. Oyun Modları'nda aktif sekme Ana Sayfa |
| `ui/components/premium/premium_toggle.gd` | `on_color` eklendi (varsayılan eski yeşil) |
| `ui/components/premium/gradient_card.gd` | `press_scale` / `press_seconds` eklendi (varsayılanlar eskisiyle aynı) |
| `ui/components/game_mode_card.gd`, `ui/components/mode_glyph.gd` (+ `.uid`) | **Silindi.** Başka kullanan yok |
| `assets/game_modes/*.svg` | **Yeni.** 31 SVG (bkz. §4) |
| `tools/generate_game_mode_art.py` | **Yeni.** Varlık üreticisi (tekrarlanabilir) |
| `i18n/en.po`, `i18n/tr.po` | 23 yeni `GM_*` anahtarı (EN + TR) |
| `tests/os39_game_modes.gd` | **Yeni.** 62 kontrol |
| `tests/smoke.gd`, `tests/run.sh` | `os39` paketi eklendi. Smoke'taki "Resume" adımı yeni geri sayımı bekliyor |
| `tests/os06_ui.gd` | Devam etmeden önce geri sayım beklentisi eklendi |
| `tests/ui_redesign.gd` | Mod Detayı, Ayarlar gibi alt menüsüz ikincil ekran olarak işaretlendi |
| `tests/game_modes_capture.gd/.tscn` | Ekran görüntüsü alıcı (gerçek kayıtlarla, oyuncu profiline dokunmadan) |

## 3. Tasarım sistemi

**Palet** (`ArenaPremiumTheme.GM_*`): BG `#080C1C`, BG2 `#101429`, Surface `#151A30`, Elevated `#1C223B`,
Border `#303955`, Mint `#25E8B5`, Mint Light `#64F5D0`, Cyan `#22E6EF`, Purple `#7954E8`, Neon Purple `#A855F7`,
Neon Pink `#F43FC1`, metin `#F8FAFF` / `#B8C0D9` / `#7D88A8`, Gold `#FCD34D`, Error `#F05276`.

**Mod vurguları:**

| Mod | Vurgu | İkincil |
|---|---|---|
| Classic | `#22E6EF` | `#7954E8` |
| Survival | `#F43F88` | `#F43FC1` |
| Marathon | `#329DFF` | `#22E6EF` |
| Zen | `#25E8B5` | `#00C9A7` |
| Extreme | `#FCD34D` | `#FF9F43` |
| Category Master | `#A855F7` | `#F43FC1` |

**Tipografi** (390 genişlikte mantıksal px, `px()` ile tek yerden ölçekleniyor):
- Ekran başlığı 28, hero 36, modal başlığı 28, kart başlığı 22.
- Açıklama 14,5 (hero'da 15,5), birincil buton 22, ikincil buton 17.
- İstatistik değeri 24, etiketi 13; süre seçeneği 18; bölüm başlığı 18.

**Boşluk:**
- Yatay kenar 20, bölüm arası 22, kart arası 12, kart iç boşluğu 16.
- Kart radius 20, modal radius 26, birincil buton radius 30.
- Birincil buton yüksekliği 60–64, ikincil 50. Dokunma hedefleri ≥ 48.

**Animasyon:**
- Liste ve detay öğeleri 200 ms fade + kısa kayma ile kademeli giriyor.
- Modal 180 ms fade + 0,95 → 1 ölçek.
- Kart basışı 0,98 ölçek, 120 ms.
- Hero 3,2 sn'lik döngüyle 6 px süzülüyor.
- Azaltılmış hareket açıksa hepsi kapalı; geri sayım rakamları yine gösteriliyor ama animasyonsuz.

## 4. Varlıklar (`assets/game_modes/`)

Bu ortamda görüntü üretici yok. Bu yüzden tüm görseller `tools/generate_game_mode_art.py` ile vektör (SVG) olarak
üretildi. Emoji, yer tutucu ya da ekran görüntüsünden kesilmiş doku yok. Toplam 31 dosya, ~65 KB.

| Tür | Dosyalar | Boyut |
|---|---|---|
| Mod ikonları | `icon_classic` (kronometre + şimşek), `icon_survival` (kalpler), `icon_marathon` (mavi kronometre + hız izleri), `icon_zen` (lotus), `icon_extreme` (altın şimşek), `icon_category_master` (mor yıldız + altın iç yıldız) | 256×256 |
| Hero'lar (her mod için ayrı) | `hero_<mod>`: neon platform, enerji halkaları, ortam ışığı, parçacıklar | 1152×768 (768×512 viewBox ×1,5) |
| Kural / istatistik glifleri | kalp, sonsuz, grafik, kupa, kronometre, süre yok, hedef, lotus, şimşek, seviye, tek hata, kategori, yıldız, oyun kolu | 128×128, beyaz (UI renklendiriyor) |
| Kontroller | `chevron_right`, `back_arrow`, `play_solid`, `pause_bars` | 128×128 |
| Arka plan | `arena_neon_background`: lacivert gradyan, köşe ışıkları, ince neon çizgiler | 780×1688 |

Arka plan statik bir doku; shader ya da sürekli animasyon yok. Bu yüzden düşük donanımlı cihazlarda maliyeti tek
bir doku çizimi kadar.

ThorVG notu: `transform` içeren path'lerde gradyan dolgu çizilmiyordu (Zen lotusunun yaprakları görünmüyordu).
Noktalar üreticide döndürülerek düzeltildi.

## 5. Ekran ayrıntıları

### 5.1 Duraklatma

- **Görünüm ve giriş:**
  - Oyun ekranı %80 karartma altında görünüyor ve tüm giriş engelleniyor.
  - Modal ekranın tamamını kaplıyor: alt menü yok, banner yok.
- **Modal:**
  - Genişlik ekranın %88'i (tablette en fazla 400 mantıksal px).
  - Zemin `#11162B`, radius 26, camgöbeği → pembe kenarlık ve mor parıltı.
  - 56 px rozet üst kenara taşıyor: koyu disk, camgöbeği/mor halka, camgöbeği çubuklar.
  - "Oyun Duraklatıldı" ve dinamik "Klasik · Seviye 1" satırı.
  - Skor (altın kupa) ve Süre (camgöbeği kronometre) kartı, aralarında ayraç var. Zen'de süre yerine "Zen" yazıyor.
- **Devam Et:**
  1. Kart gizlenir ve büyük 3 → 2 → 1 gösterilir.
  2. Bu sırada tur PAUSED kalır: zamanlayıcı ve giriş çalışmaz, ek süre verilmez.
  3. Sayım bitince `resume_requested` ile tur sürer.
  4. Geri tuşu sayımı iptal edip modala döner.
- **Yeniden Başlat / Ana Menü:** mevcut onay akışı aynen korundu. Butonlar sığarsa yan yana (EN), sığmazsa alt alta
  (TR, dar ekran) diziliyor.
- **Ses / Titreşim:** `SettingsService.set_sound` / `set_haptics` ile kaydediliyor; test profili yeniden okuyarak
  doğruluyor.
- **Rekabetçi modlar:** Ranked, Düello ve YZ Düellosu kendi ekranlarını (`ranked.tscn`) kullanıyor ve kendi
  kuralları geçerli. Bu modal yalnızca yerel `gameplay.tscn` koşularında görünüyor.

### 5.2 Oyun Modları

- Altı kart katalog sırasıyla listeleniyor. Kartlar 64 px parlayan ikon, başlık, açıklama ve vurgu renginde ok
  içeriyor; minimum yükseklik 102 px, kartlar arası 12 px.
- "Rekor: N" tercih edilen süre için kayıttaki gerçek değer. Hiç oynanmamışsa 0. Zen'de rekor yerine "Pratik" var.
  Category Master'da kategori seçilmemişse rekor satırı gösterilmiyor.
- Kart metni test ve erişilebilirlik için mod adı anahtarı. `ModeGrid` tek sütun olarak korundu.
- Alt menüde Ana Sayfa aktif. Daha önce hiçbir sekme seçili değildi; Rekabet seçili görünmüyor.

### 5.3 Mod Detayı

- 44–48 px yuvarlak geri butonu var. "Change Mode" butonu ve alt menü yok.
- 200 px süzülen hero, 36 px başlık, 15,5 px ortalı açıklama.
- Kural kartları mod tanımından üretiliyor; sayılar veri dosyalarından geliyor:

| Mod | Kart 1 | Kart 2 | Kart 3 |
|---|---|---|---|
| Survival | 3 Can (`initial_lives`) | Sonsuz | Yüksek Skor |
| Classic | Tek Hata | Sonsuz | Yüksek Skor |
| Marathon | 60 Saniye (`session_duration_ms`) | Süreli Koşu | Yüksek Skor |
| Zen | Süre Yok | Pratik | Rahat |
| Extreme | 1 Saniye | 5. Seviyeden (`minimum_level`) | Yüksek Skor |
| Category Master | Seçili Kategori | Tek Hata (gerçek kural: hata koşuyu bitirir) | Ustalık |

- **Tur Süresi:**
  - Beş eşit seçenek, 54 px.
  - Seçili seçenek: `#103B3C` zemin, camgöbeği kenarlık, `#64F5D0` metin, parıltı ve ✓.
  - Extreme yalnızca sabit "1 sn" çipini gösteriyor. Zen'de bölüm yok.
- **Seçim ve kayıt:**
  - Süre değişince istatistikler o süre için anında yenileniyor.
  - Tercih yalnızca Oyna'ya basılınca kaydediliyor (eski davranış).
- **İstatistikler:**
  - Değerler `best_for_mode` ve `mode_statistics` üzerinden geliyor.
  - Ortalama Skor = başarılı tur / koşu sayısı, çünkü skor başarılı tur sayısıdır.
  - Veri yoksa 0, Zen'in rekoru "—". Örnek ya da sahte değer yok.
- **Oyna:** mevcut `SceneRouter.play` akışını kullanıyor. İlk dokunuştan sonra kilitleniyor, ikinci dokunuş yok sayılıyor.
- **Diğer:** Zen ve Category Master'daki kategori seçicisi ve Zen pratik seviyesi aynen duruyor, premium stile
  getirildi.
- **Kaydırma:** Küçük ekranda içerik kayıyor, Oyna altta sabit.

## 6. Ekran görüntüleri (`artifacts/game_modes/`)

Hepsi gerçek Godot penceresinde `tests/game_modes_capture.tscn` ile alındı ve tek tek incelendi. Kayıtlar gerçek
store API'si ile tohumlandı: Classic 24/18/9, Survival 168/90/24, Marathon 41, Extreme 37.

| Klasör | İçerik |
|---|---|
| `before/` | Önce: liste, altı detay, duraklatma (EN, 390×844) |
| kök | Sonra: `after_game_modes`, `after_detail_<mod>`, `after_pause` — EN ve TR (390×844) |
| `sizes/<boyut>/` | 360×640, 360×800, 393×852, 412×915, 430×932, tablet 768×1024 (EN) |
| `sizes/360x640_tr/` | En dar ekran Türkçe |

Önce ve sonra:

| Önce | Sonra |
|---|---|
| `before/before_game_modes_en.png` | `after_game_modes_en.png` |
| `before/before_detail_survival_en.png` | `after_detail_survival_en.png` |
| `before/before_pause_en.png` | `after_pause_en.png` |

Yeniden üretmek için:

```bash
godot --path . res://tests/game_modes_capture.tscn -- "$PWD/artifacts/game_modes" 390x844 en after
```

İnceleme sırasında bulunan ve düzeltilenler:
- Kartlardaki "Best" yazısı harf harf kırılıyordu; satır kırılması kapatıldı.
- Play ve Resume butonlarında ikon metinden kopuktu; ikon ve metin birlikte ortalandı.
- Restart / Main Menu genişlik ölçümü yanlıştı; artık sığdığında yan yana diziliyor.
- Hero'ların ortam ışığı SVG sınırında dikdörtgen bırakıyordu; ışık tuval içine çekildi.
- Zen lotusu eksik çiziliyordu (bkz. §4 ThorVG notu).
- Survival ikonunda diğerleri gibi halka yoktu; eklendi.
- Kategori uyarısı hata kırmızısıydı; ikincil metin rengine alındı.

## 7. Duyarlı yerleşim

`os39` testi listeyi ve altı detayı EN ve TR'de şu boyutlarda açıyor: 360×640, 360×800, 390×844, 393×852,
412×915, 430×932 ve 768×1024. Kontrol edilenler:
- Hiçbir öğe yatayda taşmıyor.
- Oyna butonu her zaman ekranın içinde.

Sonuç: **PASS**, sorun listesi boş. Görsel incelemede:
- 360×640'ta detay içeriği kayıyor; Oyna sabit kalıyor.
- Duraklatma modalı kaydırmasız sığıyor.
- TR'de "Yeniden Başlat / Ana Menü" alt alta diziliyor.

## 8. Testler

### 8.1 Yeni: `os39` — 62/62 PASS

| Kapsam | Kontroller |
|---|---|
| Varlıklar | 6 ikon (256), 6 farklı hero (≥768×512), tüm glifler ve arka plan yükleniyor |
| Kartlar | Katalog sırası; her kart kendi moduna gidiyor ve kendi ikonunu gösteriyor; gerçek rekor (24 / 168 / 37, oynanmamışsa 0); Zen "Pratik"; vurgu renkleri; Ana Sayfa aktif; geri butonu |
| Detay (6 mod) | Kendi hero'su; Change Mode ve alt menü yok; kural kartları; süre kuralları (Zen gizli, Extreme sabit 1 sn, diğerleri 5 seçenek); istatistikler gerçek (Classic 24 / 3 / 17, boşsa 0); Oyna ≥ 60 px ve etkin |
| Süre | 3 sn seçilince istatistik yenileniyor; Oyna'ya kadar kayıt yok; Oyna 4 sn'yi kaydedip Classic'i 4 sn ile başlatıyor |
| Oyna | İkinci dokunuş yok sayılıyor |
| Duraklatma | Modal tam ekran ve girişi engelliyor; "Classic · Level 1"; tur içeriği gizli; geri sayımda tur PAUSED ve zamanlayıcı donuk; geri tuşu sayımı iptal ediyor; 3-2-1 sonra tur sürüyor ve modal kapanıyor |
| Ayarlar | Ses / Titreşim değişiyor ve profil dosyasından okununca kalıcı |
| Restart / Menü | Onay soruyor; onaylanınca yeni koşu açılıyor ya da ana menüye dönülüyor |
| Dil | TR metinleri (Oyun Modları, Oyun Duraklatıldı, Devam Et, Yeniden Başlat, Ana Menü, Tur Süresi, En İyi Skor, Oyunlar, Ortalama Skor, 3 Can, Sonsuz, Oyna) |
| Hareket | Hero süzülüyor; azaltılmış harekette sabit |
| Duyarlı | §7 |

### 8.2 Regresyon

`tests/run.sh` içindeki 53 paket tek tek çalıştırıldı. Toplam **1.590 PASS / 9 FAIL**; OS-38 sonrası referans
1.527 PASS / 10 FAIL idi. Kalan hataların **hiçbiri bu değişiklikten kaynaklanmıyor**:

| Paket | Sonuç | Açıklama |
|---|---|---|
| `smoke` | 718 PASS / 7 FAIL | Önceden var olan 7 game-over / Survival sonuç hatası. "Devam Et" adımı yeni geri sayımla geçiyor |
| `os39` | 62/62 PASS | Yeni |
| `ui_redesign`, `os30`, `os31`, `os33`, `os34`, `os35`, `os37`, `os38` | Hepsi PASS | |
| `os36` | 38/38 PASS | Zamana bağlı haftalık sayaç testi bu koşuda geçti |
| `matrix`, `feedback`, `sessions` | PASS | Classic, Survival ve Marathon oynanış regresyonu |
| `os20_1_ranked`, `os22`, `os23` ve diğer `--script` paketleri | PASS | Rekabetçi modlar |
| `reload` | 2 PASS / 1 FAIL | Smoke'un yazdığı profile bağlı; önceden biliniyor |
| `os09_daily` | 1 FAIL | Önceden biliniyor |
| `os17`, `os19`, `os20`, `os21` | Derleme uyarısı | `--script` ile autoload yok; önceden biliniyor |
| `os29_shop_preview` | Zaman aşımı | Önceden biliniyor |

`os06` ve `os08` smoke içinde çalışıyor ve geçiyor (mod kartları → detay → Oyna, duraklat → onay → devam).

Debug APK, Samsung A53'e (`RFCW10JVPQH`) kuruldu ve hatasız açıldı. Ekranlar cihazda elle denenmedi.

## 9. Performans

- Arka plan tek statik doku; shader yok. Hero ve ikonlar SVG'den bir kez rasterize ediliyor.
- Sürekli çalışan animasyonlar:
  - Hero'nun süzülmesi: tek tween, yalnızca konum.
  - Duraklatma geri sayımı: 3 sn.
- Kart yüzeyleri, diğer premium ekranlarda kullanılan `PremiumSurface` shader'ını paylaşıyor.
- Duraklatma modalı yalnızca duraklatınca görünür. Gizliyken çizilmiyor ve işlem yapmıyor.

## 10. Referanstan kalan farklar ve bilinen eksikler

- **Görseller vektör.** Referanstaki 3B / bulanıklık efektli render illüstrasyonlar yerine katmanlı SVG ile yakın
  bir stil üretildi. Gerçek render görseller gelirse aynı dosya adlarıyla `assets/game_modes/` altına konması yeterli.
- **Duraklatmada mini oyun gizli.** Spesifikasyon arkadaki oyunun görünmesini istiyor. HUD, skor ve arena karartma
  altında görünüyor, ancak sorunun kendisi önceki davranıştaki gibi gizli tutuldu. Aksi halde oyuncu zaman
  durmuşken soruyu inceleyebilirdi. Geri sayım sırasında da gizli kalıyor.
- **Birkaç Türkçe kısaltma.** Kural kartları dar olduğu için:
  - "Süre Sınırı Yok" yerine "Süre Yok".
  - "5. Seviyeden Başlar" yerine "5. Seviyeden".
- **Eski görseller duruyor.** `assets/modes/card_*.svg`, `crown.svg` ve `practice.svg` artık kullanılmıyor ama
  silinmedi. `icon_*.svg` İstatistik ekranında hâlâ kullanılıyor.
- **Önceden var olan hata kaydı.** Testlerde görülen "Lambda capture … was freed" hataları `ui/home/home_view.gd:180`
  satırındaki `CosmeticService.changed` bağlantısından geliyor. Bu değişiklikle ilgisi yok.
- **Fiziksel cihaz testi yok.** Android ve iOS'ta bu değişiklikten sonra çalıştırılmadı. Önerilen kontroller:
  - Duraklat → Devam Et sayımını dene.
  - Sayım sırasında Android geri tuşuna bas.
  - Sayım sırasında uygulamayı arka plana al ve geri dön.
  - 360 genişlikli bir telefonda TR metinlerini kontrol et.

## 11. Backend

Gerek yok. Bütün veriler yerel profilden okunuyor (rekor, koşu sayısı, ortalama). Sunucu API'si ya da şeması değişmedi.
