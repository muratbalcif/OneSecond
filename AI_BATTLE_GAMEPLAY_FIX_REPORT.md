# YZ Düellosu Oynanış Düzeltmesi — Uygulama Raporu

Tarih: 2026-12-05. Hiçbir ortama deploy yapılmadı, hiçbir şey commit edilmedi.

## 1. Gerçek nedenler

**Asıl hata: rekabetçi modlarda mini oyunları başka bir çizici gösteriyordu.**

Classic, Survival ve Marathon, `GameController` üzerinden gerçek mini oyun sahnelerini (`minigames/*.tscn`)
kullanır. Ranked, Düello, Günlük, YZ Düellosu ve Hızlı Maç YZ yedeği ise `ui/online/ranked_challenge.gd`
(`RankedChallenge`) kullanıyordu. Bu dosya katalog sorusunu `_draw()` ile elle çizen, ayrı ve basitleştirilmiş bir
çiziciydi:

| Sorun | Neden |
|---|---|
| Missing Number'da yalnız seçenekler var, soru yok | `RankedCatalog.challenge()` sayı dizisini hiç üretmiyordu (yalnızca `labels`). Çizici de yalnızca `expression` alanını çiziyordu; o alan da sadece Quick Math'te vardı. |
| Color Choice / Odd / Largest / Smallest / Color Conflict'te "A B C D" | Katalog bu oyunlar için yalnızca `expected` ve `["A","B","C","D"]` üretiyordu. Şekil ya da renk hiç çizilmediği için tur tamamen şansa kalıyordu. |
| Cevaplar sola dayalı, küçük | `draw_string(..., HORIZONTAL_ALIGNMENT_LEFT, 28)` ile `ThemeDB.fallback_font` kullanılıyordu. Tema, tipografi ve ortalama yoktu. |
| 2,5 sn'lik turlar 1 sn'de bitiyordu | `MiniGameContext` süreyi `RoundDuration.normalize()` ile kısaltıyordu. Katalogdaki 2500 ms, `VALUES` içinde olmadığı için 1000 ms'ye düşüyordu. Sunucu 2500 ms'ye kadar cevap kabul ettiği hâlde oyuncunun eli 1 sn'de kesiliyordu. |
| Soru geri sayım sırasında görünmüyordu | `RankedChallenge._draw()`, `_active` false iken hiçbir şey çizmiyordu; soru zamanlayıcıyla aynı karede beliriyordu. |
| Alt menü oyun sırasında açıktı | `SafeScreen._shows_bottom_navigation()` istisna listesinde `ranked.tscn` yoktu. |
| Tam genişlikte "Leave Match" butonu | Ladder modlarında `button("OS20_LEAVE_MATCH")` içerikte büyük bir buton oluşturuyordu ve onay sorulmuyordu. |

İncelenen diğer konularda sorun bulunmadı:
- Sinyaller: `RoundController` her turda `dispose()` ediyor.
- Z-index, kırpma, modulate alpha.
- Seed: sunucu ve istemci aynı türetmeyi kullanıyor.

## 2. Çözüm: tek mini oyun motoru

- `RankedChallenge` **silindi**. Rekabetçi tur artık `data/game_rules.tres` içindeki Classic tanımıyla, aynı sahne ve
  aynı `RoundController` ile oynanıyor.
- `MiniGameContext.bind_challenge()`: katalog turunu sahneye bağlar ve katalog süresini aynen korur (2500 ms).
  Classic modlarda `challenge` boştur; oradaki davranış değişmedi.
- Her Classic sahne `competitive()` iken kendi RNG'si yerine katalogdaki cevap indeksini ve değerlerini kullanır.
  Böylece aynı oyun için ikinci bir soru üretici yok. Katalog yalnızca **notlanan** değerleri (doğru indeks,
  seçenekler) sabitler, görüntüyü sahne kendisi çizer.
- `BaseMiniGame.evidence` / `record_evidence()`: kanıt, sunucunun beklediği katalog kodlamasıyla kaydedilir.
  Seçim ve kaydırmada `x` indekstir. Dokunmada konum, ortalanmış kare üzerinde 0–1000 ızgarasına çevrilir;
  böylece daire her ekranda yuvarlak kalır. Kaydedilen tek giriş, `at_ms == active_elapsed_ms` kuralına uyar.
- `RankedCatalog.present(seed, challenge)`: görüntü alanlarını aynı seed türetmesinden yeniden kurar. Eklenenler:
  Missing Number için `sequence` ve `missing_index`, Quick Math için `answer`, Color Conflict için `word_index`,
  şekil/renk oyunları için `tint`. **Hash'lenen alanlar değişmedi**, bu yüzden sunucudaki doğrulama ve
  digest'ler aynı kalıyor.
- **Backend değişikliği gerekmedi.** `backend/` içinde değişen dosya yok. Sunucu doğru indeksi ve süreyi zaten
  doğruluyor; istemci artık bu değerleri doğru gösteriyor.

YZ Düellosu ekranı yalnızca maçı yönetir: rakip, YZ planı, karşılıklı skor, tur sayısı ve sonuç. Mini oyun
içeriği bütün modlarda aynı kalitede.

## 3. Tur başlangıç sırası (zamanlayıcı senkronu)

1. `present` ve `validate` ile geçerli soru seçilir. Geçersiz soru hiç gösterilmez.
2. Classic sahne oluşturulur ve `prepare()` çağrılır.
3. Katalog verisi bağlanır ve `ChallengeSolvabilityValidator` çalışır.
4. Geri sayım (650 ms) boyunca soru görünür ve yerleşir.
5. `_renderer_ready()`: sahne görünür, boyutu sıfırdan büyük ve bağlandıktan sonra en az bir kare geçmiş olmalı.
6. `Input.flush_buffered_events()` ve ardından girdi açılır.
7. Tur zamanlayıcısı başlar.
8. YZ'nin kararı tur sonunda açıklanır. Plan maç başında seed'den sabittir; YZ cevabı doğru cevabı önceden
   göstermez.

Sahne yükleme ya da yerleşim gecikmesi oyuncunun süresinden düşmez. Online maçlarda sunucu kuralları
(`pause_intervals`, `active_elapsed_ms`) aynen korundu.

## 4. Geçersiz soru davranışı

- **YZ Düellosu:** tur "void" olur ve iki taraf için de sayılmaz. Ekranda "Tur atlandı — sayılmadı" görünür. Bot
  skoru ve `ai_result().rounds` buna göre düşülür. Oyuncuya mağlubiyet ya da süre aşımı yazılmaz.
- **Ranked / Düello / Günlük:** sunucu turu atlayamadığı için maç mevcut teknik hata yoluyla kapanır
  (`OS10_TICKET_INVALID`, ağ toleransı). RP cezası uygulanmaz.
- Katalog deterministik olduğu için yeniden üretim, sunucuyla uyumsuzluk yaratırdı; bu yüzden uygulanmadı.
  Bunun yerine 10.000 soru önceden doğrulandı ve hepsi geçerli çıktı (bkz. doğrulama raporu).

## 5. Uyumluluk kaydı

`RankedCatalog.COMPATIBILITY` her katalog oyunu için `enabled` ve `minimum_duration_ms` değerlerini tutar.
Kapatılan ya da süresi yetmeyen bir oyun hiç gösterilmez ve turu void olur. Şu an 10 oyunun hepsi açık. Matris
için doğrulama raporuna bakın.

## 6. Ekran düzeni (`ui/online/ranked_screen.gd`)

Yukarıdan aşağıya:
1. **Kompakt başlık:** küçük çıkış ikonu (×), mod başlığı, gerekiyorsa duraklat ikonu.
2. **Skor tablosu:** solda oyuncu avatarı ve büyük camgöbeği skor, altında tam genişlikte isim. Ortada VS ve
   "Tur X / 10". Sağda bot avatarı, büyük mor skor, altında "AI" etiketi ve isim. Uzun isim üç noktayla kısalır.
3. **Durum satırı:** solda Hazır / Başla! / Doğru / Kaçırdı / Süre doldu, sağda kalan saniye. Altında ince
   zamanlayıcı çubuğu.
4. **Talimat**, 5. **soru**, 6. **cevaplar:** mini oyunun kendisinde, tek blok hâlinde ve aralarında boşluk
   olmadan.
7. **10 tur göstergesi:** doğru nane yeşili, yanlış pembe, süre aşımı amber, void gri, aktif tur camgöbeği
   çerçeveli.

Diğer davranışlar:
- Alt menü gizli. Reklam banner'ı zaten `set_ranked_session_active(true)` ile kapalıydı, korunuyor.
- Çıkış ikonu ve Android geri tuşu onay penceresi açar ("Oynamaya Devam Et" / "Maçı Terk Et"). Pencere açıkken
  tur bekletilir. Terk etme kuralları değişmedi: Ranked/Düello'da `player_exit`, YZ'de sunucu oturumuna `leave`.
- Geri bildirim: doğru cevapta yeşil çerçeve, ✓ ikonu ve kısa nabız animasyonu; yanlışta pembe çerçeve; süre
  aşımında amber çerçeve. Azaltılmış hareket ayarı açıksa animasyon yok. Tempo aynı kaldı (350 ms).

## 7. Tipografi (merkezi)

Ölçeklendirme tek yerden yapılıyor: `ArenaPremiumTheme.GAME_TYPE` ve `game_font()`. Değerler 390 mantıksal
piksellik referansa göre yazıldı ve tek bir kez `UNIT = 1080/390 ≈ 2,77` ile çarpılıyor. Viewport 1080 genişlik ve
`canvas_items` + `expand` ile çalıştığı için ikinci bir ölçekleme yok.

| Bileşen | Mantıksal px | 1080 tuvalde px |
|---|---:|---:|
| Ana soru / talimat-soru (`question`) | 26, kalın | 72 |
| Matematik ifadesi (`expression`) | 44, kalın | 122 |
| Sayı dizisi (`sequence`) | 36, kalın | 100 |
| Cevap seçeneği (`answer`) | 30, kalın | 83 |
| Oyuncu skoru (`score`) | 34, ekstra kalın | 94 |
| VS (`versus`) | 26 | 72 |
| Oyuncu adı (`name`) | 16, yarı kalın | 44 |
| Tur göstergesi (`round`) | 15 | 42 |
| Zamanlayıcı (`timer`) | 19, kalın | 53 |
| Talimat (`instruction`) | 19 | 53 |
| YZ etiketi (`ai_badge`) | 13 | 36 |
| İkincil metin (`secondary`) | 14 | 39 |

Cevap butonları da aynı kaynaktan geliyor:
- Yükseklik 82, köşe yarıçapı 16, ızgara boşluğu 12 mantıksal px.
- Metin yatay ve dikey ortalı.
- `ArenaPremiumTheme.answer_style()` kullanılıyor; Godot'nun varsayılan buton görünümü kullanılmıyor.

## 8. Renk paleti

`ArenaPremiumTheme` içine şu sabitler eklendi: `GAME_BG #0C1020`, `GAME_SURFACE #191F33`,
`GAME_ELEVATED #20263D`, `GAME_CORRECT #5EE8B1`, `GAME_INCORRECT #F05276`, `GAME_TIMEOUT #FCD34D`,
`QUESTION_HIGHLIGHT #B49AFF`. `AiBattleUi` paleti spesifikasyonla hizalandı: camgöbeği `#22E6EF`, çerçeve
`#343B61`, ikincil metin `#C2C9E2`. Missing Number'daki "?" mor (`#B49AFF`).

## 9. Değiştirilen dosyalar

| Dosya | Değişiklik |
|---|---|
| `core/mini_game_context.gd` | `challenge`, `bind_challenge()` (katalog süresi aynen korunur) |
| `core/challenge_solvability_validator.gd` | Rekabetçi turda süre ve uyumluluk kontrolü |
| `core/online/ranked_catalog.gd` | `COMPATIBILITY`, `supports()`, `present()`, `validate()` |
| `minigames/base_mini_game.gd` | `evidence`, `competitive()`, `record_evidence()` |
| `minigames/choice_grid.gd` | Katalog indeksi ve tonu; kompakt 2×2 yerleşim; premium kart; `layout_answer_buttons`, `draw_answer`, `place_band` |
| `minigames/missing_number.gd` | Katalogdan dizi; RichText dizi + mor "?"; 2×2 cevap butonları |
| `minigames/numeric_challenge.gd` | Katalogdan Quick Math; büyük ifade ("a − b = ?"); cevap butonları |
| `minigames/color_conflict.gd` | Katalogdan mürekkep ve kelime; geniş renk butonları (simge + ad) |
| `minigames/swipe_direction.gd`, `tap_target.gd`, `dont_tap.gd` | Katalog yönü, konumu ve kanıtı |
| `minigames/shared/challenge_prompt.gd` | Talimat boyutu merkezi tokendan |
| `ui/online/ranked_screen.gd` | Yeni düzen, tek motor, hazır-olunca-başlat, void tur, onaylı çıkış, geri bildirim |
| `ui/online/ranked_challenge.gd/.tscn` | **Silindi** |
| `ui/online/ranked_target.gd` | `evidence` artık temel sınıfta |
| `ui/competition/ai_battle_ui.gd` | Skor tablosu düzeni ve tipografi tokenları, palet |
| `ui/design_system/arena_premium_theme.gd` | Oyun tipografisi, cevap stili, oyun paleti |
| `ui/safe_screen.gd` | `ranked.tscn` alt menüyü gizler |
| `i18n/en.po`, `i18n/tr.po` | 7 yeni OS38_* anahtarı (EN + TR) |
| `tests/os38_ai_gameplay.gd` (yeni), `tests/smoke.gd`, `tests/run.sh`, `tests/os20_1_ranked.gd` | Testler |
| `tests/ai_battle_gameplay_capture.gd/.tscn` (yeni) | Ekran görüntüsü aracı |

## 10. Bilinen eksikler

- Şekil, renk ve kaydırma sorularının çeşitliliği katalogla sınırlı: oyun başına 4×4 = 16 farklı soru, kaydırmada
  4. Daha fazlası katalog sürümü (`RANKED_CATALOG_VERSION`) ve backend değişikliği gerektirir; ayrı iş olarak
  bırakıldı.
- Missing Number ve Quick Math seçeneklerinde sunucu katalogu nedeniyle negatif yanlış seçenekler görülebilir
  (ör. −2). Doğru cevap her zaman tektir ve seçenekler arasındadır; sorular geçersiz değil ama ileride katalogla
  iyileştirilebilir.
- Classic modda minimum süre filtresi uygulanmadı. Oyunun 1 saniye kimliğini değiştirir; bu yüzden yalnız
  rekabetçi katalogda uygulandı.
- Fiziksel Android ve iOS'ta **test edilmedi** (bkz. UI test raporu).
