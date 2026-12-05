# OS-34 — Seasons & Ranked Play Premium Yeniden Tasarımı: Uygulama Raporu

Tarih: 2026-12-05 · Durum: uygulandı, commit edilmedi · Üretim sezonu etkinleştirilmedi, üretime dağıtım yapılmadı.

## 1. Özet
Seasons ve Ranked Play ekranları referans görsellerdeki yapıya göre baştan kuruldu. Her iki ekran yalnızca mevcut sunucu
uç noktalarından (`/ranked/*`, `/seasons/*`) veri okur. RP hesabı, lig eşikleri, bilet imzalama, doğrulama, terk cezası,
sezon kapanışı ve ödül dağıtımı değiştirilmedi. Yeni bir sıralama, sezon ya da ödül sistemi eklenmedi.

## 2. Değişen / Eklenen Dosyalar
- `ui/competition/competition_premium.gd` (yeni): saf sunum kuralları ve ortak yapı taşları (`class_name CompetitionPremium`).
- `ui/competition/season_dashboard_screen.gd`: yeniden yazıldı.
- `ui/competition/ranked_dashboard_screen.gd`: yeniden yazıldı.
- `ui/competition/ranked_league_badge.gd`: lig dokusunu en-boy oranını koruyarak çizer, `reveal()` animasyonu (azaltılmış hareketi dikkate alır).
- `ui/design_system/arena_premium_theme.gd`: `RANKED_ASSETS`, `LEAGUES`, `LEAGUE_COLORS`, `league_texture()`, `league_color()`.
- `ui/safe_screen.gd`: `season_dashboard.tscn` alt menüde Competition sekmesine bağlandı.
- `assets/ranked/*.svg`, `assets/ranked/leagues/*.svg`, `assets/ranked/LICENSE.md` (yeni).
- `backend/src/ranked/rating.service.ts`: geçmiş öğelerine `event_kind` eklendi (bkz. §17).
- `i18n/en.po`, `i18n/tr.po`: 89 yeni `OS34_*` anahtarı (EN + TR).
- `tests/os34_ranked_seasons.gd`, `tests/os34_fixtures.gd`, `tests/os34_capture.gd/.tscn` (yeni); `tests/smoke.gd`, `tests/run.sh` kaydı.

## 3. Seasons Ekranı Yapısı
Başlık → "Competitive Seasons" hero kartı (defne çelenkli kupa + takvim) → durum kartı → üç gezinme kartı
(Ranked Play, Season Rewards, Season History) → nane rengi "Play Ranked" düğmesi → (aktif sezonda) Season Leaderboard →
alt menü (Competition seçili).

## 4. Sezon Durumları
`CompetitionPremium.season_state()` sunucu yaşam döngüsünü şu durumlara eşler: LOADING, NO_ACTIVE_SEASON,
UPCOMING_SEASON, ACTIVE_SEASON, FINALIZING, COMPLETED_SEASON, SIGN_IN_REQUIRED, OFFLINE, ERROR, FEATURE_DISABLED.
Ağ hataları hiçbir zaman "aktif sezon yok" olarak gösterilmez; OFFLINE/ERROR kartları Retry sunar.
`/seasons/current` yalnızca ACTIVE/FINALIZING döndürdüğü için sezon yoksa herkese açık `/seasons` listesinden ileri
tarihli SCHEDULED sezon aranır. DRAFT ve CANCELLED sezonlar istemci tarafında da elenir.

## 5. Geri Sayım
Kalan süre sunucunun `server_time` değeri + yanıt anından bu yana geçen monoton cihaz süresiyle hesaplanır
(`remaining_ms`). Saniyede bir yerel olarak güncellenir; sunucuya periyodik istek atılmaz. Sıfıra ulaşıldığında durum
bir kez yeniden yüklenir. Hedef zaman okunamazsa geri sayım yerine "—" gösterilir; sahte geri sayım yoktur.

## 6. Season Rewards
Ödüller `/seasons/current` içindeki `rewards` dizisinden ve oyuncunun `/seasons/:id/me` kaydından okunur. Kart durumları:
Locked, Eligible, Pending, Granted, Not eligible. "Claim" düğmesi yoktur; ödüller sezon sonunda sunucu tarafından
otomatik verilir. Önizleme hiçbir şey vermez. Sunucu ödülü GRANTED bildirirse yalnızca mevcut `acknowledge` çağrısı yapılır.
Sezon yoksa uydurma ödül listelenmez.

## 7. Season History
`/seasons/me/history` imleçli sayfalama ile okunur (Load more). Boşsa "Henüz geçmiş sezon yok" kartı ve Seasons'a dönüş
düğmesi gösterilir. Her kart sezon numarası, adı, tarih aralığı, final ligi, RP, sıra ve verilen SC'yi sunucudan gösterir.

## 8. Ranked Play Ekranı Yapısı
Başlık → "Ranked Competition" hero (defne çelenkli hedef + taç) → lig kartı → aktif sezon şeridi (sunucu bildirirse) →
üç istatistik kartı (Games, Accuracy, Reaction) → Recent Games paneli → Play Ranked → Leaderboards ve Seasons düğmeleri.

## 9. Lig Kartı ve Lig Bilgisi
Lig rozeti, lig adı, RP, sonraki lige ilerleme çubuğu ve "X League · N RP left" satırı tamamen `/ranked/me` verisinden gelir.
En üst ligde (Legend) sonraki lig yoktur; "Maximum League" yazar. (i) düğmesi "League overview" penceresini açar:
sunucunun lig listesi ve aralıkları, oyuncunun ligi "Current" olarak işaretli, ardından gerçek kurallar (RP değişimi, terk
cezası, doğrulanmamış koşuların sayılmaması).

## 10. Lig Rozetleri
Yedi ayrı rozet: bronze (altıgen + kupa), silver (yuvarlak kalkan), gold (sivri kalkan + defne), platinum (sekizgen kristal),
diamond (eşkenar dörtgen mücevher), master (kanatlı arma + taç), legend (yıldız patlaması + taç).
Not: Mesajdaki `~/Desktop/*.svg` dosyaları macOS izinleri (TCC, EPERM) nedeniyle okunamadı; rozetler projeye özgü olarak
`assets/ranked/leagues/<id>.svg` altında üretildi. Masaüstü dosyaları aynı adlarla (`bronze.svg` vb.; `bronz.svg` →
`bronze.svg`) bu klasöre kopyalanırsa kod değişikliği gerekmeden kullanılır.

## 11. İstatistik Kartları
Games, Accuracy, Reaction sunucu ortalamalarından gelir. Hiç maç yoksa Games "0", Accuracy ve Reaction "—" gösterir
(0% / 0 ms gibi yanıltıcı değerler kaldırıldı).

## 12. Recent Games ve Ranked History
Son 5 olay Recent Games panelinde, tamamı "View All" ile açılan geçmiş sayfasında (sunucu imleci, 20'şer) listelenir.
RP değişimi renklidir: pozitif nane, negatif kırmızı, sıfır gri. Terk edilen koşular "Abandoned" etiketlidir.
Boş durumda "No ranked matches yet" gösterilir. Rakip bilgisi uydurulmaz.

## 13. Play Ranked Akışı
Oturum, özellik bayrağı ve bağlantı kontrolü → maç hazırlık sayfası (kurallar, terk cezası uyarısı) → mevcut OS-20.1 bilet
akışı (`/competitive-runs/start`). `_starting` koruması ve düğmenin devre dışı bırakılması ile çift dokunuş tek koşu açar;
reddedilen başlatma tekrar denenebilir.

## 14. Paylaşılan Durumlar
Oturum açılmamış: "Sign in to compete" + Sign In / Create Account (istek atılmaz). Çevrimdışı ve hata: açıklama + Retry.
Özellik kapalı: "Unavailable" kartı (istek atılmaz). Yükleme: iskelet kartlar.

## 15. Gezinme
Her iki ekranda alt menüde Competition seçilidir. Geri: önce lig penceresini kapatır, sonra alt sayfadan ana sayfaya,
ana sayfadan Competition'a döner. Seasons ↔ Ranked karşılıklı bağlantılıdır.

## 16. Yerelleştirme
89 yeni anahtar EN ve TR olarak eklendi (lig adları: Bronz, Gümüş, Altın, Platin, Elmas, Usta, Efsane; "%s Lig").
TR'de taşan "Liderlik Tabloları" etiketi "Sıralamalar" olarak kısaltıldı.

## 17. Backend Değişikliği
`GET /ranked/history` öğelerine `event_kind` alanı eklendi (mevcut `eventKind` sütunu; ek alan, geriye uyumlu).
Terk edilen koşuyu etiketlemek için gerekiyordu. `tsc --noEmit` temiz. Göç, eşik ya da hesaplama değişikliği yok.
"Review / rejected" durumları gösterilmez: doğrulanmamış koşular derece geçmişine hiç girmez.

## 18. Duyarlı Yerleşim ve Erişilebilirlik
Genişlik en fazla 1180 mantıksal birim; uzun telefonlarda kartlar ve aralıklar spesifikasyon üst sınırlarına kadar büyür
(`fit_tall`), kısa telefonlarda temel boyutlar korunur ve sayfa kaydırılır. Dokunma hedefleri ≥ 44 pt. Azaltılmış hareket
ayarı rozet animasyonunu kapatır. Emoji kullanılmadı; tüm görseller SVG varlıklarıdır.

## 19. Varlıklar
`assets/ranked/` altında 18 illüstrasyon + 7 lig rozeti, projeye özgü üretildi (`LICENSE.md`). Mevcut kimliklerle çakışan dört
varlık `rk_` önekiyle adlandırıldı. Referans ekran görüntüsü arka plan dokusu olarak kullanılmadı.

## 20. Testler
`tests/os34_ranked_seasons.gd` (`smoke.tscn -- os34`, `run.sh`'a kayıtlı): 66 kontrol, 0 hata. Kapsam: tüm sezon durumları,
gizli DRAFT/CANCELLED, geri sayım doğruluğu/sıfırda yenileme/yoklama yapmama, ödül durumları ve Claim olmaması, geçmiş
(boş/dolu), 7 ayrı rozet, RP ilerlemesi ve maksimum lig, lig penceresi, istatistiklerde "—", Recent Games (boş/dolu,
+/−/0 RP, terk), sayfalama, çift başlatma koruması, oturum/çevrimdışı/hata/kapalı durumları, EN/TR anahtarları,
360×640 / 390×844 / 430×932 yerleşim ve 44 pt hedefler (EN+TR), Competition sekmesi, geri gezinme.
Test verileri `tests/os34_fixtures.gd` içindedir ve ekranların `api` ara yüzü üzerinden verilir; üretime hiçbir sezon ya da
skor eklenmez.

## 21. Regresyon Sonuçları
Tam `run.sh` satır satır çalıştırıldı. Yeni hata yok. Bilinen, önceden var olan hatalar: smoke ×4 (game over/survival),
reload ×3, os09_daily, os17 kaynak sızıntısı, os19/os20/os21 derleme hataları. os29_shop_preview da `--script` modunda
otomatik yükleme tanımlayıcıları (SettingsService, MonetizationService) bulunamadığı için derlenmiyor ve takılıyor; aynı
hata HEAD (82b5ba4) kopyasında da doğrulandı, bu iş tarafından eklenmedi. os24_seasons, os20_1_ranked, ui_redesign, os30,
os31, os33 ve os34 son değişikliklerden sonra yeniden çalıştırıldı: hepsi 0 hata. Son `smoke` çalıştırması 7 hata verdi
(game over / survival / OS-09 sonuç / gameplay geçişi); bunlar oyun sonu akışına ait, daha önceki notlarda da ×7 olarak
kayıtlı ve Seasons/Ranked koduna dokunmuyor.

## 22. Ekran Görüntüleri (`artifacts/os34/`)
seasons_before/after, seasons_no_active, seasons_upcoming, seasons_active, seasons_rewards, seasons_history, seasons_tr,
seasons_offline; ranked_before/after, ranked_bronze, ranked_legend, ranked_leagues, ranked_recent_games, ranked_history,
ranked_tr, ranked_signed_out; small_screen (360×640), visual_comparison (referans / önce / sonra, her iki ekran).
Tümü 390×844 pencerede gerçek oluşturulmuş ekranlardan alındı ve tek tek incelendi. Görsel benzerlik yüzdesi verilmedi;
"piksel-piksel birebir" iddia edilmez. Bilinen farklar: referanstaki ikon çizimleri birebir değil, projeye özgü SVG'ler;
dolu Recent Games ile Play Ranked 390×844'te kaydırma gerektirir.

## 23. Çalıştırılmayanlar ve Riskler
- Fiziksel Android testi: NOT RUN.
- Fiziksel iOS testi: NOT RUN.
- Gerçek sunucuya karşı uçtan uca test yapılmadı (yalnızca fixture'lar). Backend `event_kind` alanı dağıtılmadan önce eski
  sunucu bu alanı göndermez; istemci bu durumda olayları "Completed" sayar.
- Masaüstündeki rozet SVG'leri kullanılamadı (§10).
