# OS-30 — Onboarding Yeniden Tasarımı: Uygulama Raporu

Tarih: 2026-12-06 · Production deploy **yapılmadı**, commit **yapılmadı**.

## 1. Bulunan hata: eğitimde hedef renk / soru görünmüyordu

**Kök neden:** `TutorialChallengeRunner._hide_builtin_prompt()`, mini oyunu yerleştirdikten sonra içindeki tüm `Label` düğümlerini gizliyordu. Gizlenenler arasında motorun kendi talimatı (`ChallengePrompt`, örn. "Tap GREEN") da vardı. Ekranda bunun yerine yalnız genel bir başlık kalıyordu ("İlk mücadele! · Doğru renge dokun."). Oyuncu hangi rengi seçeceğini göremiyordu.

**Düzeltme:**

- Gizleme fonksiyonu kaldırıldı. Talimat artık doğrudan gerçek oyun motorundan geliyor ve görünür.
- Renk görevinde talimat hedef renkle boyanıyor ("Tap Yellow" sarı).
- Başlıkta büyük bir hedef renk önizlemesi var; rengi oyunun `correct_index` değerinden alıyor.
- Test bunu doğruluyor: önizleme hedef renkle aynı, talimat ekranda görünüyor ve motorun ürettiği metinle aynı (regresyon testi).

## 2. Adımlar

| Adım | Ne var |
|---|---|
| 1 Hoş geldin | Gerçek logo (şeffaf `android_adaptive_foreground.svg` + `home/logo.svg` yazı) ve nabız animasyonu. Neon şimşekler, uçuşan mini oyun simgeleri ve parçacıklar. "How Fast Are You?" başlığı. Mini oyun sayısı kayıtlı oyun listesinden okunuyor (sabit "30" yok). Neon kumanda görseli ve "Let's Play →". |
| 2 Eğitim | "Eğitim 1/3" etiketi, kronometre ikonu ve mekanik adı. Sırasıyla **renk → şekil → tepki**; üçü de kayıtlı gerçek mini oyunlar (`color_choice`, `odd_shape`, `tap_target`), sabit tohumla. 2x2 büyük kartlar oyunun kendisinden. Süre çubuğu soru tamamen göründükten sonra (0,6 sn) başlıyor; daha önce dokunulursa o anda başlıyor. Anında "Doğru!" (nane) / "Olmadı. Tekrar dene!" (pembe) geri bildirimi, ses ve titreşim. Sınırsız tekrar; oyuncu istatistiklerine dokunulmuyor. |
| 3 Hız seçimi | Üç dikey, resimli kart: Rahat 5 sn (yeşil yaprak), **Dengeli 3 sn (camgöbeği şimşek, "Önerilen")**, Ekstrem 1 sn (turuncu/kırmızı alev). Seçili kart parlıyor ve altında onay işareti var. İlk kurulumda varsayılan **Dengeli** (önceden kayıtlı 1 sn yüzünden Ekstrem seçili geliyordu). Tekrar oynatmada oyuncunun kayıtlı hızı. Seçim "Devam et" ile kaydediliyor. |
| 4 Başlangıç ödülü | Hafifçe süzülen altın sandık ve yanıp sönen konfeti. Altın kartta büyük "+100 SC". "Play Your First Game →" seçilen süreyle Klasik modu başlatıyor. |

**Ortak:**

- Altta animasyonlu adım göstergesi: aktif adım geniş nane renkli hap.
- Adım geçişinde yumuşak solma.
- Sağ üstte "Atla" (son adım hariç). Sol üstte "01 / 04".
- Ana buton 58 pt yüksekliğinde; "Atla" 48 pt dokunma alanında.

## 3. Korunan davranışlar

- **Atla / devam et / tekrar oynat:**
  - `onboarding_step` her adımda kaydediliyor; uygulama kapanırsa aynı adımdan devam ediliyor.
  - Ayarlar → Eğitim ile tekrar oynatılabiliyor. Tekrar oynatmada ödül kartı yok ve buton "Ana Menü".
- **Ödül bir kez:**
  - `SettingsService.grant_onboarding_reward()` değişmedi. Cüzdan işlem kimliği (`onboarding_welcome_bonus`) sayesinde ikinci kez verilmiyor.
  - Ödül yalnız ilk kurulumda ve son adımda veriliyor. os16 bunu test ediyor.
- **Reklam / giriş yok:**
  - Onboarding'de giriş zorlanmıyor.
  - İlk Klasik oyun için `suppress_ads_for_first_run` aynen ayarlanıyor; os16 testleri geçiyor.
- **Oyuncu verisi:** kayıt biçimi değişmedi; yeni alan eklenmedi.
- **Ayarlar:**
  - Azaltılmış hareket açıkken nabız, süzülme, konfeti ve geçiş animasyonları kapanıyor.
  - Ses `FeedbackService` üzerinden, titreşim `HapticService` üzerinden; ikisi de kullanıcının ayarlarına uyuyor.
- **Süre:** dört adım + üç kısa görev ≈ 30–45 sn. Her görev bir dokunuş; geri bildirim 0,55 sn sürüyor.

## 4. Değişen / eklenen dosyalar

- `ui/tutorial_screen.gd`: ekran yeniden yazıldı (neon arka plan, 20 pt kenar boşluğu, güvenli alan, dört adım).
- `ui/onboarding/onboarding_widgets.gd`: yeniden kullanılabilir premium bileşenler:
  - Metin, görsel, ana buton (ok sonda), etiket.
  - Animasyonlu adım noktaları, hız kartı (GradientCard), ödül kartı.
  - Tasarım sistemi renkleri: `#0B1020`, `#151B30`, `#5CF2C2`, `#22D3EE`, `#8B5CF6`, `#FF4D8D`, `#FFD166`, `#F5F7FF`, `#A8B2CC`.
- `ui/onboarding/tutorial_challenge_runner.gd`:
  - Talimat gizleme kaldırıldı.
  - Süre ancak soru göründükten sonra başlıyor.
  - Doğru/yanlış geri bildirimi, yanıt sinyali (`answered`), talimat metnini ve hedef rengi veren yardımcılar eklendi.
- Yeni görseller:
  - `tools/generate_onboarding_art.py` → `assets/onboarding/`:
    - `welcome_stage`, `gamepad`
    - `chest`, `confetti`
    - `speed_relaxed`, `speed_balanced`, `speed_extreme`
- Çeviriler `i18n/en.po`, `i18n/tr.po`:
  - Güncellenen: `ONBOARD_WELCOME_SLOGAN`, `ONBOARD_START` (Let's Play / Hadi Oynayalım), `ONBOARD_READY_TITLE`, `ONBOARD_PLAY_FIRST`, `ONBOARD_SPEED_TITLE`.
  - Yeni: `ONBOARD_WELCOME_COUNT` (%d), `ONBOARD_TUTORIAL_STEP`, `ONBOARD_MECHANIC_*`, `ONBOARD_CORRECT`, `ONBOARD_TRY_AGAIN`, `ONBOARD_RECOMMENDED`, `ONBOARD_SPEED_*_DESC`, `ONBOARD_REPLAY_DONE`.
- Testler:
  - Yeni `tests/os45_onboarding.gd`; `tests/smoke.gd` ve `tests/run.sh`'a birer satırla eklendi.
  - Ekran görüntüsü aracı `tests/onboarding_capture.gd/.tscn`.

Backend, migration ya da bayrak değişikliği **yok**.

## 5. Test sonuçları

- **os45 onboarding: 23/23.** Kapsadığı konular:
  - Dinamik oyun sayısı, logo, adım noktaları, Atla.
  - Görünür talimat (regresyon) ve hedef önizlemesi.
  - Sürenin soru göründükten sonra başlaması, yanlış/doğru geri bildirimi, sınırsız tekrar.
  - Mekanik sırası; varsayılan Dengeli; hız seçiminin kaydedilmesi.
  - Ödül kartı yalnız ilk kurulumda; Atla son adımda yok.
  - EN/TR anahtarları; 360×640, 390×844 ve tablette (768×1024) taşma olmaması, butonun ekranda ve 48 pt üstünde kalması.
- **os16 onboarding: 41/41** (süre kaydı, ödülün tek seferlik olması, devam etme, reklam bastırma, eğitim alanı).
- **Smoke: 718 PASS / 7 FAIL.** Yedi hata bu işten önce de vardı (oyun sonu `ACTION_RESTART` vb.). Onboarding akışları (yeni profil, atlama, tekrar oynatma) geçiyor.
- **Not — `ERROR:` satırları:** Hem os45 hem os43 çalışırken `Parse JSON failed` görülüyor. Kaynak, açılışta `OnlineService`'in yaptığı bir isteğin JSON olmayan yanıtı (`online_http.gd:44`). Onboarding koduyla ilgisi yok; `run.sh` bu satırları hata sayıyor.
- **Ekran görüntüleri:** `artifacts/onboarding/` (EN ve TR, 390×844, 360×640, tablet).

## 6. Deploy

Otomatik deploy yapılmadı. İstemci değişikliği, mağaza veya telefon derlemesiyle gider:

```bash
godot --headless --path . --export-debug "Android" export/reflex-rush.apk
```
