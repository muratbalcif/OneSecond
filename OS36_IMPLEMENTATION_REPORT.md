# OS-36 — Daily & Weekly Challenge Premium Yeniden Tasarımı: Uygulama Raporu

Tarih: 2026-12-05 · Durum: uygulandı, commit edilmedi · Üretime dağıtım yapılmadı.

## 1. Mevcut Mimari Analizi
- **Yerel Daily Challenge:** `ProgressionScreen` (`scenes/progression.tscn`) içindeki `page = &"daily"` sayfası.
  - Veriler `DailyChallenge` (tarih, süre ve el modundan türeyen kimlik; `ROUND_COUNT = 10`) ve `PlayerProgression`
    içindeki `daily_challenges` (yapılandırma başına skor) ile `reward_ledger` (`daily:<tarih>:completion`) alanlarından
    okunur.
  - Sıfırlama UTC'ye göredir (`ProgressionClock.next_day`).
- **Weekly Challenge:** aynı ekranda `page = &"weekly"`.
  - Hedefler `PlayerProgression.weekly_objectives()` ile okunur; bu liste `ProgressionCatalog.RULES.weekly_objectives`
    havuzundan haftalık döndürülür.
  - Tamamlama ödülü defter (ledger) üzerinden talep edilir (`ProgressionService.claim`).
- **Doğrulanmış çevrimiçi günlük meydan okuma:** ayrı bir ekran (`ui/competition/daily_dashboard_screen.gd`,
  `scenes/daily_dashboard.tscn`) ve sunucu tarafından yönetilir. Bu işte **değiştirilmedi**.
- Eski sayfalar düz `PanelContainer` kartlardan oluşuyordu ve altta geniş bir boşluk kalıyordu (bkz.
  `daily_before.png`, `weekly_before.png`).

## 2. Referans Görsel Analizi
**Daily:**
1. Başlık ve geri oku.
2. Işık huzmeleri içinde mor 2.5D takvim ve camgöbeği onay işareti.
3. "Today's Challenge" hapı.
4. İki satırlık kural metni.
5. Üç sütunlu kural kartı (10 Rounds / +1 Per Correct / Continue After Miss).
6. "Round Duration" başlığı ve 5 eşit süre düğmesi (seçili olan camgöbeği neon, onay işaretli).
7. Tarih, ödül ve sıfırlama bilgisini içeren mor bilgi kartı.
8. Parlak nane-camgöbeği "Play Challenge" düğmesi ve alt menü.

**Weekly:**
1. Mor kaideli, defneli altın kupa.
2. Mor genel bakış kartı: takvim, başlık, hafta ve XP hapları, geri sayım, ilerleme çubuğu.
3. Ayrı ikonlu üç hedef kartı.
4. Hediye kutulu Rewards kartı.

Referanstaki "0 / 3" ile kısmen dolu çubuk tutarsızlığı bilinçli olarak tekrarlanmadı: 0/3'te çubuk boştur.

## 3. Daily Challenge Yeniden Tasarımı
`ChallengeView.daily()` (`ui/progression/challenge_view.gd`) şu sırayı kurar:
1. **Hero:** `ch_calendar_hero`, 120–150 pt.
2. **Bugünün Mücadelesi hapı:** `PremiumSurface`, camgöbeği → mor kenarlık.
3. **Kural metni:** `PROG_DAILY_RULES % ROUND_COUNT`, ikinci cümleden sonra satır kırılır.
4. **Kural kartı:** üç eşit sütun ve ince ayraçlar.
5. **"Round Duration" başlığı** ve premium görünümlü paylaşılan `DurationSelector`.
6. **Bilgi kartı (`DailyInfo`):** tarih (UTC), ödül durumu, konfigürasyona özel kişisel rekor ve sonraki sıfırlama.
7. **Yerel kayıt notu:** `PROG_LOCAL_RECORDS`.
8. **Play Challenge:** `HomeView.premium_play` (OS-35 Play düğmesinin paylaşılan hâli), #36F59B → #00CFE8.

Başlık `ProgressionDashboardView.header` ile kuruldu ve diğer premium sayfalarla aynı hizalamayı kullanıyor.

## 4. Weekly Challenge Yeniden Tasarımı
`ChallengeView.weekly()` şu bölümleri kurar:
- `ch_trophy_hero`.
- **`WeeklyOverview`:** hafta kimliği, haftalık XP, canlı geri sayım, tamamlanan/toplam hedef ve camgöbeği → nane çubuğu.
- **Hedef kartları:** her hedef için `ChallengeView.objective_card()` ile dinamik olarak (sayı sabit değil).
- **`RewardsCard`:** hediye kutusu ve ok; mevcut Rewards sayfasını açar.

Hafta tamamlandığında mevcut defter durumu gösterilir:
- Talep edilebilir ödül varsa mevcut `_claim` akışına bağlı **Claim reward** düğmesi.
- Talep edildiyse "Claimed".
- Kayıt yoksa "Completed".

## 5. Premium Görsel Varlıklar
`assets/challenges/` altında yeni özgün SVG'ler:

| Varlık | Açıklama |
|---|---|
| `ch_calendar_hero` | Metalik mor gövde, üç halka, parlayan camgöbeği onay, huzme ve parıltılar |
| `ch_trophy_hero` | Altın kupa, mor kaide, mor-pembe defne, magenta arka ışık |
| `ch_target` | Camgöbeği hedef |
| `ch_target_gold` | Altın hedef ve ok |
| `ch_infinity` | Mor sonsuzluk |
| `ch_clock` | Camgöbeği kronometre |
| `ch_play` | Camgöbeği-nane oynat |
| `ch_check` | Nane onay rozeti |

Yeniden kullanılanlar: `home_gift` (OS-35), `weekly_calendar`, `star_gold`, `trophy_gold`, `play_dark` ve diğer hedef
türleri için `bolt_yellow`, `home_controller`, `stopwatch`, `flame`, `home_flame`, `cat_all`.
Spec WebP önerse de mevcut sistemle tutarlı olsun diye SVG kullanıldı; vektör olduğu için her yoğunlukta keskin.

## 6. Yeniden Kullanılan UI Bileşenleri
`ArenaPremiumTheme`, `GradientCard`, `PremiumSurface`, `PremiumProgressBar`, `StatusPill`, `IllustratedIcon`,
`NeonButton` (`HomeView.premium_play` aracılığıyla), `DurationSelector`, `PremiumBackdrop(&"progression")`,
`ProgressionDashboardView.header`, `ArcadeBottomNavigation`, `SafeScreen`.
Yeni bir tasarım sistemi veya ayrı bir alt menü eklenmedi.

## 7. Gradyan ve Neon Uygulaması
Kartlar `PremiumSurface` shader'ını kullanır: iki renkli gradyan dolgu, iki renkli kenarlık, dış parlama, iç parlama ve
spot ışığı. Spec renkleri doğrudan kullanıldı (#22E6EF, #21F2CC, #8B42FF, #B879FF, #D946EF, #FFD34D …).
- Süre düğmeleri `StyleBoxFlat` ile çizilir: seçiliyken #0F3A44 dolgu, camgöbeği kenarlık ve gölge-parlama; değilken
  #15192F dolgu ve soluk mor kenarlık.
- Ek tam ekran bulanıklık veya parçacık sistemi yok.

## 8. Gerçek Meydan Okuma Verisi Entegrasyonu
Hiçbir referans değeri sabit yazılmadı.

| Gösterilen | Kaynak |
|---|---|
| Tur sayısı | `DailyChallenge.ROUND_COUNT` |
| Doğru başına puan, yanlışta devam | `DailyChallenge.POINTS_PER_CORRECT`, `DailyChallenge.CONTINUES_AFTER_MISS` |
| Tarih ve sıfırlama | `ProgressionClock` |
| Günlük XP | `RULES.daily_completion_xp` |
| Haftalık XP | `RULES.weekly_completion_xp` |
| Hafta kimliği | `weekly_challenge.id` |
| Hedefler, ilerleme ve hedef değerleri | `weekly_objectives()` |
| Geri sayım | `next_week - now` |

`DailyChallenge.POINTS_PER_CORRECT` ve `CONTINUES_AFTER_MISS` yalnızca mevcut motor davranışını UI için adlandıran
sabitlerdir; oyun mantığı değişmedi.

## 9. Ödül Koruması
Ekranlar hiçbir şey yazmaz; testler, açılıştan sonra progression verisinin değişmediğini doğrular.
- Tamamlanmış günlük meydan okumada "İlk tamamlama ödülü" yeniden gösterilmez; yerine "Ödül kazanıldı" çıkar.
- Saat geri alınmışsa ödül satırında `PROG_CLOCK_ROLLBACK` görünür.
- Haftalık talep düğmesi ilk dokunuşta kilitlenir. Defterin kendisi zaten tek seferlik ödeme yapar (`claimed_at`).
- Rewards rozetinde yalnızca gerçekten talep edilmemiş defter kayıtları sayılır.

## 10. Yerel ve Çevrimiçi Meydan Okuma Ayrımı
Bu iş yalnızca yerel Daily/Weekly sayfalarını değiştirdi. Doğrulanmış çevrimiçi günlük meydan okuma (sunucu
yapılandırması, resmi deneme kuralları, liderlik tablosu) ayrı ekranında aynen duruyor. Kurallar birleştirilmedi.
Reklam politikası değişmedi; `daily` modu interstitial engelini koruyor (os21/os25 testlerinde).
Bilgi kartının altındaki "Rekorlar bu cihazda saklanır" notu, yerel rekorların doğrulanmış skor olmadığını belirtir.

## 11. Duyarlı Yerleşim
- `fit_tall`, uzun ekranlarda hero, CTA ve kartları referans oranlarına büyütür; kısa ekranlarda içerik kaydırılır.
- Hedef kartları ayrı satırlar olarak büyür.
- Ölçüm, düzen oturduktan sonra (bir kare ve 0,2 sn sonra) tekrarlanır. Bu, ardışık açılışlarda içeriğin alt menünün
  altına kayması hatasını giderdi.
- Testlerle doğrulanan, 360×640, 390×844 ve 430×932 boyutlarında EN/TR:
  - yatay taşma yok;
  - dokunma hedefleri ≥ 44 pt;
  - kırpılan metin yok;
  - içerik alt menünün altında değil;
  - ≥ 844 yükseklikte kaydırma gerekmiyor;
  - süre düğmeleri eşit genişlikte.
- Tablette `_fit_dashboard_width` telefon sütununu ortalar (mevcut davranış).

## 12. Yerelleştirme
- 14 yeni `OS36_*` anahtarı EN ve TR olarak eklendi; tablodaki Türkçe karşılıklar kullanıldı ("Günlük Mücadele",
  "Bugünün Mücadelesi", "Tur Süresi", "Mücadeleyi Başlat", "Henüz rekor yok" …).
- Mevcut anahtarlar yeniden kullanıldı: `PROG_DAILY_RULES`, `PROG_CHALLENGE_DATE`, `PROG_UTC_RESET`,
  `PROG_REWARDS`, `PROG_MISSION_*`, `PROG_CLAIM`, `PROG_CLAIMED`, `PROG_COMPLETED`, `PROG_LOCAL_RECORDS`.
- TR `PROG_RESETS_IN` "Sıfırlanma: %s" yerine "Yenilenmesine %s" oldu (spec). Bu değişiklik Missions sekmesinde de
  geçerli.

## 13. Değişen Dosyalar
**Yeni:**
- `ui/progression/challenge_view.gd`
- `assets/challenges/*.svg` ve `LICENSE.md`
- `tests/os36_challenges.gd`, `tests/os36_capture.gd` ve `.tscn`

**Değişen:**
- `ui/progression/progression_screen.gd`: daily/weekly premium sayfa, başlık, `_fit_challenge_height`, Play çift dokunuş
  kilidi, oturum boyunca süre hatırlama, haftalık talep durumu, `_update_reset` → `ChallengeView.countdown`.
- `core/progression/daily_challenge.gd`: `POINTS_PER_CORRECT`, `CONTINUES_AFTER_MISS` (belge sabitleri).
- `ui/design_system/arena_premium_theme.gd`: `CHALLENGE_ASSET_DIR`, `CHALLENGE_ASSETS`, `texture()` dalı.
- `ui/home/home_view.gd`: Play düğmesi `premium_play()` olarak paylaşıma açıldı. Home'un renkleri değişmedi.
  OS-35 kart illüstrasyonlarının ekran kenarını aşması da düzeltildi.
- `i18n/en.po`, `i18n/tr.po`.
- `tests/smoke.gd`, `tests/run.sh` (os36 kaydı).

## 14. Varlık Kaynakları ve Lisans
Tüm `ch_*.svg` dosyaları bu proje için çizilmiş özgün çalışmalardır (`assets/challenges/LICENSE.md`). Yeniden kullanılan
varlıklar daha önceki OS-30–OS-35 işlerindeki özgün varlıklardır. Üçüncü taraf varlık veya referans kırpıntısı yok.

## 15. Test Sonuçları
`tests/os36_challenges.gd` 38 kontrolün tamamını geçti. Kapsam:
- **Varlıklar:** varlık yükleme, hedef ikon eşlemesi.
- **Kurallar ve geri sayım:** geri sayım biçimi; kural kartının gerçek değerleri.
- **Daily:**
  - süre seçici (tüm süreler, kayıtlı süreyle başlama);
  - yeni oyuncu durumu;
  - süre değişince konfigürasyona özel rekor;
  - ekrana dönünce süre korunması;
  - render'ın ödül vermemesi;
  - tamamlanmış durum;
  - saat geri alma.
- **Weekly:**
  - sıfır, kısmi ve tamamlanmış ilerleme;
  - talep ve talep edilmiş durumu;
  - dinamik hedef sayısı;
  - eski haftada geri sayım gösterilmemesi.
- **Paylaşılan:**
  - misafir, oturum açmış ve çevrimdışı durumlar;
  - azaltılmış hareket;
  - zamanlayıcıların ekranla birlikte serbest bırakılması;
  - 3 boyut × 2 dil yerleşimi;
  - alt menü;
  - Rewards gezinmesi;
  - Play çift dokunuş kilidi;
  - seçili süreyle sabitlenmiş günlük koşunun başlaması.

Regresyon (`./tests/run.sh` içeriği hata olsa da durmadan koşturuldu): bkz. bu raporun sonundaki "Regresyon Sonucu".

## 16. Performans Sonuçları
Statik SVG dokuları Godot'un kaynak önbelleğinden bir kez yüklenir. Geri sayım, mevcut 1 sn'lik `Timer` ile yalnızca
etiket metnini günceller ve ağ isteği yapmaz. Zamanlayıcı ve tween'ler ekranın çocuğudur ve ekranla birlikte serbest
kalır (testte kontrol edildi). Bir kerelik bir `SceneTreeTimer` (0,2 sn) yerleşimi yeniden ölçer.
FPS veya bellek ölçümü yapılmadı; sayısal performans sonucu verilmiyor.

## 17. Görsel Karşılaştırma
`artifacts/os36/visual_comparison.png` sırasıyla şu panelleri gösterir: referans Daily | önce | sonra | referans
Weekly | önce | sonra.
İşlenmiş ekran görüntüleri incelendi:
- Bölüm sırası, hero illüstrasyonları, hap başlık, kural kartı, süre seçici, bilgi kartı, Play düğmesi, genel bakış
  kartı, ikonlu hedef kartları ve hediye kutulu Rewards kartı referansla eşleşiyor.
- Referans 451×794 oranında, çekimlerimiz 390×844 (daha uzun ekran). Bu yüzden dikey aralıklar referanstan biraz
  daha geniş.

Benzerlik yüzdesi verilmiyor ve "piksel-mükemmel" iddia edilmiyor.

## 18. Kalan Görsel Farklar
- Takvim ve kupa illüstrasyonları özgün SVG çizimlerdir. Referanstaki yüksek ayrıntılı render'lara göre daha az doku
  ve yansıma içerir; görüntü üretme aracı kullanılmadı.
- Başlıktaki geri düğmesi, diğer premium ekranlarla tutarlı olsun diye daire içinde; referansta yalın ok.
- Bilgi kartında referansta olmayan bir "kişisel rekor" satırı ve kartın altında "Rekorlar bu cihazda saklanır" notu
  var (spec §8/§11 gereği).
- Süre düğmelerindeki onay işareti referanstan biraz küçük.
- Seçim geçişi animasyonsuz (anlık); hedef tamamlama vurgusu ve ödül vurgusu animasyonları eklenmedi.
- Play başlığının italik varyantı yazı tipi nedeniyle belirgin değil (OS-35'teki ile aynı).
- `daily_offline.png`, çevrimiçi görüntüyle aynıdır: yerel günlük meydan okuma çevrimdışı da tam çalışır.

## 19. Bilinen Sınırlamalar
- **Android fiziksel cihaz testi: NOT RUN.** Telefona yalnızca derleme kurulumu yapıldı, elle ekran doğrulaması bu
  rapora dahil değil.
- **iOS fiziksel cihaz / simülatör testi: NOT RUN.**
- Seçilen günlük süre uygulama oturumu boyunca hatırlanır, diske yazılmaz. Böylece kayıt biçimi ve oyuncunun genel
  tur süresi tercihi değişmedi. Uygulama yeniden başlayınca kayıtlı genel süreye döner.
- Hesap değişimi ve bulut senkronizasyonu için ayrı bir senaryo koşturulmadı. Ekran her açılışta ve
  `ProgressionService.changed` ile güncel veriyi okur.
- Doğrulanmış çevrimiçi Daily ekranı bu işte yeniden tasarlanmadı (§10).

## Regresyon Sonucu
Tüm `./tests/run.sh` paketleri, ilk hatada durmadan sırayla koşturuldu: 1432 PASS, 9 FAIL.
- **Geçenler:** `os36` (38/38), `ui_redesign`, `os30`, `os31`, `os33`, `os34`, `os35`, `matrix`, `feedback`,
  `sessions`, ayrıca `smoke` içindeki `os09_ui` (günlük ekran, süre seçici, sabitlenmiş koşu) ve diğer `--script`
  testlerinin geneli.
- **Hatalar OS-36 öncesiyle aynı ve bu işten bağımsız:**
  - `smoke`: bilinen 7 oyun sonu (Play Again / game over) kontrolü.
  - `reload`: 1 süreç yeniden başlatma kontrolü.
  - `os09_daily`: "midnight" kontrolü.
  - `os17_purchases`, `os19_competition`, `os20_ranked`, `os21_daily`, `os29_shop_preview`: `--script` modunda
    autoload tanımlayıcıları derlenmiyor. `os29_shop_preview` ayrıca kapanmadan takılı kaldığı için elle durduruldu.
- **Android:** debug APK derlendi ve Samsung A53'e kuruldu (lastUpdateTime 2026-12-05 18:23:57). Ekran üzerinde elle
  doğrulama yapılmadı: NOT RUN.
