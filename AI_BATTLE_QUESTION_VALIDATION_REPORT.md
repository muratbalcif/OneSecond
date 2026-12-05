# YZ Düellosu Soru Doğrulama Raporu

Test: `tests/os38_ai_gameplay.gd` (`godot --headless --path . res://tests/smoke.tscn -- os38 <dizin>`).
Tarih: 2026-12-05.

## 1. Yöntem

- **Seed:** 1.000 farklı seed (`md5("os38:<i>")`), her biri 10 tur. Katalog her seed'de 10 oyunu birer kez
  dizdiği için oyun başına tam **1.000 soru** çıkar. Aynı soru sayıyı şişirmek için tekrar üretilmedi.
- **Doğrulama:** her soru `RankedCatalog.present()` ve ardından `RankedCatalog.validate()` ile kontrol edildi.
  Kurallar:
  - İçerik var (talimat, digest, Missing Number dizisi, Quick Math cevabı).
  - Tam 4 seçenek var ve hepsi birbirinden farklı.
  - Doğru cevap seçenekler arasında ve yalnızca bir kez geçiyor.
  - Notlanan indeks doğru seçeneği gösteriyor.
  - Missing Number dizisi aritmetik, adımı sıfırdan farklı, boşluk 1. ya da 2. sırada.
  - Color Conflict'te kelime ile mürekkep farklı.
  - Dokunma hedefi tahtanın içinde.
  - Kaydırma yönü etiketiyle eşleşiyor.
  - Süre kataloğa eşit ve oyunun minimum süresinin üstünde.
- **YZ ve oyuncu aynı yapılandırmada mı:** `AiBots.simulate(seed)` her turda aynı mini oyunu oynuyor ve tepki süresi
  turun süresini aşmıyor.
- **Görüntü:** oyun başına 200 soru (toplam 2.000) gerçek Classic sahnesine bağlandı. `RoundController.prepare()`
  ve `ChallengeSolvabilityValidator` geçmeli. Ayrıca kontrol edildi:
  - Sahnedeki doğru indeks kataloğunkine eşit.
  - Talimat boş değil.
  - Missing Number dizisinde tek bir "?" var ve seçenekler katalogla aynı sırada.
  - Quick Math ifadesi görünüyor.
  - Color Conflict'te mürekkep ve kelime doğru.
  - Kaydırma yönü doğru.
- **Negatif testler:** bilinçli olarak bozulan 9 soru doğru gerekçeyle reddedildi.

## 2. Sonuçlar

| Mini oyun | Üretilen | Farklı soru | Geçersiz | Sahnede doğrulanan |
|---|---:|---:|---:|---:|
| tap_target | 1.000 | 1.000 | 0 | 200 |
| color_choice | 1.000 | 16 | 0 | 200 |
| odd_shape | 1.000 | 16 | 0 | 200 |
| largest_shape | 1.000 | 16 | 0 | 200 |
| smallest_shape | 1.000 | 16 | 0 | 200 |
| missing_number | 1.000 | 280 | 0 | 200 |
| swipe_direction | 1.000 | 4 | 0 | 200 |
| quick_math | 1.000 | 549 | 0 | 200 |
| color_conflict | 1.000 | 12 | 0 | 200 |
| dont_tap | 1.000 | 1 | 0 | 200 |
| **Toplam** | **10.000** | | **0** | **2.000** |

- Başarısız seed yok: "no invalid question in 10,000 (0 failed)".
- YZ/oyuncu uyuşmazlığı yok: 10.000 turun tamamında aynı oyun ve süre.
- "Farklı soru" sütunu katalogdaki olası soru sayısıdır. Şekil ve renk oyunlarında doğru konum (4) × renk tonu (4)
  = 16; kaydırmada 4 yön; Don't Tap tek tip.

## 3. Negatif doğrulama (hepsi PASS)

| Bozulma | Beklenen gerekçe |
|---|---|
| Missing Number dizisi yok | `missing_content` |
| Dizi aritmetik değil (1, 2, 4, 8) | `ambiguous_sequence` |
| Aynı seçenek iki kez | `duplicate_answers` |
| Doğru cevap seçeneklerde yok | `missing_correct_answer` |
| Notlanan indeks yanlış seçeneği gösteriyor | `missing_correct_answer` |
| Süre oyunun minimumunun altında (Quick Math 1 sn) | `unsupported_duration` |
| Renk kelimesi mürekkeple aynı | `invalid_visual` |
| Hedef tahtanın dışında | `invalid_visual` |
| Talimat boş | `missing_content` |

Çalışma zamanında geçersiz soru hiç gösterilmez. YZ Düellosu'nda tur void olur ve iki taraf için de sayılmaz.
Sunucuyla oynanan maçlarda maç teknik hata olarak kapanır. Bu yol test edildi: kopya seçenekli bir soru enjekte
edildi; tur gösterilmedi, kayıp ya da süre aşımı yazılmadı, bot puanı düşüldü.

## 4. Mini oyun uyumluluk matrisi

Kaynak: `RankedCatalog.COMPATIBILITY`. Katalog süresi, sunucu katalogu (`RANKED_CATALOG`) ile aynı.

| Mini oyun | Classic sahne | Katalog süresi | Minimum süre | YZ Düellosu | Not |
|---|---|---:|---:|---|---|
| tap_target | `tap_target.tscn` | 2.000 ms | 1.000 ms | Açık | Basit refleks |
| dont_tap | `dont_tap.tscn` | 2.000 ms | 1.000 ms | Açık | Dokunmamak başarı sayılır |
| swipe_direction | `swipe_direction.tscn` | 2.000 ms | 2.000 ms | Açık | Büyük ok ortada |
| color_choice | `choice_grid.tscn` | 2.500 ms | 2.000 ms | Açık | Etiketli renk daireleri |
| odd_shape | `choice_grid.tscn` | 2.500 ms | 2.000 ms | Açık | Kare / daire |
| largest_shape | `choice_grid.tscn` | 2.500 ms | 2.000 ms | Açık | Çarpan 1,25 / en fazla 0,79 |
| smallest_shape | `choice_grid.tscn` | 2.500 ms | 2.000 ms | Açık | Çarpan 0,43 / en az 0,70 |
| color_conflict | `color_conflict.tscn` | 2.500 ms | 2.000 ms | Açık | Simge ipucu da var |
| missing_number | `missing_number.tscn` | 3.000 ms | 3.000 ms | Açık | Dizi + mor "?" |
| quick_math | `numeric_challenge.tscn` | 3.000 ms | 3.000 ms | Açık | "a ∘ b = ?" |

- Katalog dışındaki 20 Classic oyun (hafıza, sürükleme, çoklu dokunma vb.) rekabetçi katalogda hiç yok; yalnızca
  Classic, Survival ve Marathon'da oynanır. Bu bilinçli bir karar: sunucu tarafında taşınabilir bir doğrulama
  sözleşmeleri yok.
- Kapatılan bir oyun olmadı. Hepsi doğrulamayı geçti. Bir oyun sorun çıkarırsa `enabled: false` ile anında
  kapatılabilir.

## 5. Süre ve zorluk

Minimumlar spesifikasyondaki başlangıç önerileriyle uyumlu: 1 sn basit refleks; 2 sn şekil, renk ve yön; 3 sn
matematik ve dizi. Katalog süreleri bu minimumların hepsinin üstünde. YZ zorluğu soru karmaşıklığını değiştirmez;
yalnızca botun doğruluğunu ve tepki süresini değiştirir. Botun en yavaş tepkisi bile her turda `süre − 50 ms`
altında kalıyor (`AiBots.validate()`).
