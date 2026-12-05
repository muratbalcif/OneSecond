# YZ Düellosu Arayüz ve Regresyon Test Raporu

Tarih: 2026-12-05. Godot 4 headless (otomatik testler) ve pencereli Godot (ekran görüntüleri), macOS.
Deploy yapılmadı, commit yapılmadı.

## 1. Yeni otomatik testler: `os38` (35/35 PASS)

`tests/os38_ai_gameplay.gd`, `tests/run.sh` içine `os38` olarak eklendi. Soru testleri için doğrulama raporuna
bakın. Oyun ekranında doğrulananlar:

| Kontrol | Sonuç |
|---|---|
| Maç sırasında alt menü gizli | PASS |
| Tam genişlikte "Leave Match" yerine küçük çıkış ikonu | PASS |
| Geri sayımda tur zamanlayıcısı başlamamış (`elapsed == 0`) | PASS |
| Missing Number dizisi "?" ile görünüyor | PASS |
| Zamanlayıcı yalnızca soru yerleştikten sonra başlıyor | PASS |
| Missing Number 3.000 ms, şekil turları 2.500 ms (eskiden 1 sn'ye düşüyordu) | PASS |
| Doğru cevap turu kazandırıyor; kanıt katalog kodlamasında (indeks, `at_ms == active_elapsed_ms`) | PASS |
| Skor tablosu güncelleniyor; "Correct" ve ✓ ikonu | PASS |
| 10 tur göstergesi | PASS |
| Yanlış cevap → "failed", kanıt doğru indeksle kaydediliyor | PASS |
| Don't Tap'te dokunmamak başarı sayılıyor, süre aşımı değil | PASS |
| Cevap verilmezse süre aşımı (tam süre, amber) | PASS |
| Geçersiz soru gösterilmiyor; kayıp ya da süre aşımı yazılmıyor; tur iki taraf için de sayılmıyor | PASS |
| Çıkış onay soruyor ve turu bekletiyor; "Oynamaya Devam Et" kaldığı yerden sürdürüyor | PASS |
| YZ maçı ranked koşusu açmıyor (RP yok) | PASS |

## 2. Regresyon (tüm paketler tek tek)

`tests/run.sh`, `set -e` nedeniyle önceden var olan smoke hatalarında durduğu için 53 paket tek tek çalıştırıldı.
Toplam **1.527 PASS / 10 FAIL**. Hataların **hiçbiri bu değişiklikten kaynaklanmıyor**:

| Paket | Sonuç | Açıklama |
|---|---|---|
| `smoke` | 717 PASS / 7 FAIL | Önceden var olan 7 game-over / Survival sonuç hatası; OS-37 öncesinde de vardı |
| `ui_redesign`, `os30`, `os31`, `os33`, `os34`, `os35` | Hepsi PASS | |
| `os36` | 37 PASS / 1 FAIL | "weekly reset countdown" tam koşuda düşüyor, tek başına geçiyor. Zamana bağlı OS-36 testi; dokunulmayan kod |
| `os37` | 61/61 PASS | Skor tablosu yeniden düzenlendi, test geçiyor |
| `os38` | 35/35 PASS | Yeni |
| `reload` | 2 PASS / 1 FAIL | Smoke'un yazdığı profile bağlı; smoke düştüğü için beklenen sonuç |
| `matrix`, `feedback`, `sessions` | PASS | "Otuz mini oyun SafeScreen içinde sığıyor" yerleşim testi dahil, Classic EN/TR |
| `os09_daily` | 1 FAIL | HEAD'de de düşüyor |
| `os17`, `os19`, `os20`, `os21` | Derleme hatası | `--script` ile autoload yok; önceden biliniyor |
| `os29_shop_preview` | Zaman aşımı | Önceden biliniyor |
| `os20_1_ranked` | 54/54 PASS | Silinen sahne kontrolü uyumluluk kaydı kontrolüyle değiştirildi |
| `os22`, `os23`, `os24`, `os27`, `os28` ve diğerleri | PASS | |

Modlar bazında:
- **Classic, Survival, Marathon:** `GameController` yolu değişmedi. `sessions`, `matrix` ve smoke'un oynanış testleri
  geçiyor. Ortak sahnelerin yeni yerleşimi Classic'te de denetlendi (aşağıda ekran görüntüleri).
- **Ranked, Online Düello, Günlük:** aynı ekran ve aynı katalog. Kanıt kodlaması ve digest değişmedi; `os20_1`,
  `os22` ve `os23` geçiyor.
- **YZ Düellosu ve Hızlı Maç YZ yedeği:** ikisi de `SceneRouter.ai_match` ile aynı ekrana gelir; `os37` ve `os38`
  geçiyor.
- **Duraklat / sürdür:** Classic duraklatma smoke'ta test ediliyor. Ladder modlarında duraklatma yok ama arka plana
  alma askıya alıyor. Onay penceresi turu bekletiyor ve sürdürüyor.
- **Backend:** değişiklik yok, `backend/` dokunulmadı. Bu yüzden backend testleri yeniden koşulmadı; son durum için
  `OS37_TEST_REPORT.md`'ye bakın.

## 3. Ekran görüntüleri (`artifacts/ai_battle_gameplay/`)

Hepsi gerçek Godot penceresinde `tests/ai_battle_gameplay_capture.tscn` ile alındı ve tek tek incelendi.

| Klasör | İçerik |
|---|---|
| `before/` | Düzeltme öncesi, 10 mini oyun (EN, 390×844). Missing Number'da dizi yok; şekil ve renk oyunlarında "A B C D"; sola dayalı küçük metin; alt menü açık; tam genişlikte Leave Match |
| kök | Düzeltme sonrası 10 mini oyun, EN ve TR (390×844). Ayrıca geri bildirim durumları: `missing_number_correct`, `quick_math_wrong`, `tap_target_timeout`, `color_choice_leave` (onay penceresi) |
| `sizes/<boyut>/` | 360×640, 360×800, 393×852, 412×915, 430×932 ve tablet 768×1024 (EN); 360×640 TR |
| `classic/` | Aynı sahnelerin Classic moddaki görünümü |

İnceleme notları:
- Bütün boyutlarda soru, cevaplar ve tur göstergesi ekrana sığıyor; kaydırma gerekmiyor.
- En dar ekranda (360×640) Color Conflict bloğu sığıyor; kartlar küçülüyor ama metinler okunuyor.
- TR'de "Yerel Oyuncu / Cyber Bot", "Tur 1 / 10" ve "YZ" etiketi taşmıyor. Önceki sürümde isimler "Local P…"
  şeklinde kesiliyordu; isim alt satıra alınarak düzeltildi.
- Cevap metinleri yatay ve dikey ortalı, kalın ve 30 mantıksal px. Kartlar yuvarlak köşeli, premium yüzeyli.
- Missing Number'daki "?" mor.
- ✓ ikonu ilk denemede koyu renkli bir SVG yüzünden görünmüyordu; açık renkli ikonla değiştirildi ve tekrar
  doğrulandı.

Önce ve sonra (390×844, EN):

| Önce | Sonra |
|---|---|
| `before/before_missing_number_en.png` | `after_missing_number_en.png` |
| `before/before_odd_shape_en.png` | `after_odd_shape_en.png` |
| `before/before_quick_math_en.png` | `after_quick_math_en.png` |
| `before/before_color_conflict_en.png` | `after_color_conflict_en.png` |

Görüntüleri yeniden üretmek için:

```bash
godot --path . res://tests/ai_battle_gameplay_capture.tscn -- "$PWD/artifacts/ai_battle_gameplay" 390x844 en after
```

## 4. Çalıştırılmayanlar

- **Fiziksel Android: ÇALIŞTIRILMADI** (bu değişiklikten sonra).
- **Fiziksel iOS: ÇALIŞTIRILMADI.**
- Gerçek dokunmatik ekranda kaydırma eşiği, çentik ve güvenli alan payları ile gerçek sunucuya karşı Ranked/Düello
  maçı denenmedi. Otomatik testler bunları yerel bilet ve sahte girişlerle kapsıyor.
- Önerilen cihaz kontrolleri:
  - Her mini oyunu bir kez oyna.
  - Çıkış onayını ve Android geri tuşunu dene.
  - Maç sırasında uygulamayı arka plana al ve geri dön.
  - TR dilinde 360 genişlikli bir telefonda kontrol et.
