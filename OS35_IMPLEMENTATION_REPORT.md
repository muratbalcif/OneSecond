# OS-35 — Ana Ekran (Home) Premium Yeniden Tasarımı: Uygulama Raporu

Tarih: 2026-12-05 · Durum: uygulandı, commit edilmedi · Üretime dağıtım yapılmadı.

## 1. Mevcut Durum Analizi
Home, `ui/menu_screen.gd` (`MenuScreen`, `Page.MENU`) içinde kuruluyordu ve aynı sınıf oyun sonu sayfasını da çiziyordu.
Eski düzen şuydu: basit seviye/XP başlığı, düz logo, büyük nane rengi Play, iki ince Game Modes / Missions satırı ve bir
Daily Challenge satırı. Personal Best ile Daily Streak kartları yoktu. Ortada geniş bir boşluk kalıyordu (bkz.
`artifacts/os35/home_before.png`). Alt menü, banner yuvası ve güvenli alan `SafeScreen` tarafından yönetiliyor.
Oyun sonu sayfası bu işte değiştirilmedi.

## 2. Referans Analizi
Referans yukarıdan aşağıya şöyle: avatar halkası, "Lv. 2", XP çubuğu ve "45 / 130 XP"; sağda SC cüzdan hapı (+); ışık
huzmeli neon "REFLEX RUSH" logosu; "✦ Fast Reflex Games"; iki yanında chevron olan parlak nane-yeşil Play; iki eşit kart
(Game Modes: camgöbeği, Missions: pembe; illüstrasyon, başlık, alt metin, ok rozeti); hediye kutulu Daily Challenge kartı;
iki eşit istatistik kartı (Personal Best ve alevli Daily Streak); en altta alt menü.

## 3. Yerleşim
`HomeView` (`ui/home/home_view.gd`, yeni) dikey bir `VBoxContainer`. Sırası: `HomeHeader` → `LogoHero` → `Tagline` →
`PlayRow` → `Features` → `DailyChallenge` → `Stats`. `MenuScreen._build_menu` bunu bir `HomeScroll` içine yerleştirir.
Genişlik en fazla 460 mantıksal px ve ortalanır.
`fit_height()` (`ArenaPremiumTheme.fit_tall`), uzun telefonlarda logo, Play, kartlar ve boşlukları referans oranlarına doğru
büyütür. Kısa telefonlarda temel boyutlar korunur ve içerik kaydırılır; metin küçültülmez.

## 4. Arka Plan
`PremiumBackdrop` için yeni bir `&"home"` varyantı eklendi. Mor-lacivert dikey gradyan (#21124A → #0C0E25 → #120E2E),
üstten ışık huzmeleri ve hafif parçacıklar kullanır. Referans ekran görüntüsü doku olarak kullanılmadı.

## 5. Başlık
Avatar düğmesi 52 pt'dir ve Profile'a gider. İçinde donanımlı avatar ile `avatar_ring` bulunur. Seviye `HOME_LEVEL`,
XP çubuğu `PremiumProgressBar` ve XP metni `HOME_XP` ile gösterilir.
Değerler `ProgressionService.progression.level_progress()` içinden okunur ve seviye içi ilerlemeyi gösterir. Maksimum
seviyede `OS35_MAX_LEVEL` görünür.
Çevrimiçi servis yapılandırılmış ve durum DEGRADED ise başlıkta `OfflinePill` görünür.

## 6. Logo
Mevcut `logo` dokusu ve yeni `home_logo_glow.svg` kullanılır. Logo `STRETCH_KEEP_ASPECT_CENTERED` ile çizildiği için
bozulmaz. Açılışta 0,22 sn'lik bir solma animasyonu vardır; azaltılmış hareket açıksa animasyon yoktur.

## 7. Play
`NeonButton` "Play" kullanılır: nane → yeşil gradyan, parlama ve 34 yarıçap. Ortalanmış bir `Face` katmanı (play simgesi
ve büyük başlık) çizilir; düğme metni `ACTION_PLAY` anahtarı olarak kalır (erişilebilirlik ve testler için). İki yanda
`home_chevron` vardır.
Kişiselleştirilmiş Classic seçiliyse metin `ACTION_PLAY_PRACTICE` olur.
`_starting` kilidi çift dokunuşta yalnızca bir koşu başlatır ve düğme devre dışı kalır. Mod ve süre
`SceneRouter.preferred_configuration()` üzerinden korunur.

## 8. Game Modes
Camgöbeği bir `GradientCard` kullanılır: `home_controller` illüstrasyonu, `HOME_GAME_MODES`, `OS35_MODES_DESC` ve ok
rozeti. Kart `SceneRouter.modes()` çağırır.

## 9. Missions
Pembe kart: `home_target`, `PROG_MISSIONS`, `OS35_MISSIONS_DESC`. `SceneRouter.progression(&"missions")` çağırır.

## 10. Daily Challenge
`HomeView.daily_state()` bugünün yerel `DailyChallenge` kaydını, Missions ekranının okuduğu şekilde okur. Üç durum
vardır:
- **Available:** `HOME_DAILY_DESC`.
- **In progress:** "Today's best: N" (`OS35_DAILY_BEST`).
- **Completed:** `OS35_DAILY_DONE`, çubuk dolu, hediye soluk.

Oyunda günde tek bir günlük meydan okuma olduğu için ilerleme **0 / 1** veya **1 / 1** gösterilir. Referanstaki "1 / 3"
uydurulmadı. Hediye gerçek tamamlama ödülünü temsil eder; Home hiçbir ödül vermez (testle doğrulandı).

## 11. Personal Best
`HomeView.personal_best()`, `SaveService.store.best_for_mode()` ile yalnızca seçili mod, süre ve kategorinin rekorunu
okur. Farklı modlar ya da süreler karıştırılmaz.
Kayıt yoksa ya da konfigürasyon rekor için uygun değilse (alıştırma veya yardımlı mod) "—" ve `OS35_NO_RECORD`
gösterilir. Kartın altında mod etiketi yer alır (ör. "Classic · 1s"). Kart Statistics ekranına gider.

## 12. Daily Streak
Değer `profile.current_daily_streak` içinden gelir; yeni bir seri kuralı eklenmedi. Alevler, `ProgressionService`
içindeki mevcut kilometre taşlarına (3, 7, 14, 30, 60, 100) göre çizilir:
- 7 güne kadar her gün bir alevdir.
- Daha uzun kilometre taşlarında 7 alev orantılı dolar.
- 100'ü geçince 7 alevin hepsi yanar.

İpucu metni bir sonraki kilometre taşını gösterir. Referanstaki 5 günlük döngü uydurulmadı.

## 13. Cüzdan
`PremiumWalletPill`, `CosmeticService.wallet_balance()` değerini gösterir ve `CosmeticService.changed` ile güncellenir.
"+" düğmesi `SceneRouter.shop_sc()` çağırır ve SC paketleri sayfası açılır.

## 14. Reklamlar
Reklam sıklığına ve yerleşim mantığına dokunulmadı. Banner rezervasyonu Home'u alt menünün üstünde kalacak şekilde
küçültür; rezervasyon 0 olduğunda (Remove Ads) alan kapanır. İkisi de testle doğrulandı.
`home_banner_enabled.png` yalnızca ayrılan yuvayı gösterir; yerel reklam görünümü yalnızca cihazda çizilir.

## 15. Yeniden Kullanılan Bileşenler
`ArenaPremiumTheme` (`px`, `label`, `icon`, `font`, `fit_tall`), `GradientCard`, `PremiumSurface`, `NeonButton`,
`IllustratedIcon`, `PremiumProgressBar`, `PremiumWalletPill`, `StatusPill`, `PremiumBackdrop`, `ArcadeBottomNavigation`,
`SafeScreen`, `WalletChip.grouped`.

## 16. Varlıklar
`assets/home/` altında yeni SVG'ler: `home_controller`, `home_target`, `home_calendar`, `home_gift`, `home_flame`,
`home_flame_off`, `home_logo_glow`, `home_chevron`, `home_arrow`. `ArenaPremiumTheme.HOME_ASSETS` ile kayıtlıdır ve
mevcut `logo`, `coin` ve `avatar_ring` dokularını da kapsar. Emoji kullanılmadı.

## 17. Lisans
Tüm yeni SVG'ler bu proje için çizilmiş özgün çalışmalardır (`assets/home/LICENSE.md`). Üçüncü taraf varlık eklenmedi.

## 18. Duyarlı Yerleşim
- 360×640, 390×844 ve 430×932 EN/TR için test edildi: taşma yok, dokunma hedefleri ≥ 44 pt, kart çiftleri eşit, içerik
  alt menünün altına girmiyor, logo oranı korunuyor, sabit genişlikli etiketler kırpılmıyor.
- 360×640'ta içerik kaydırılır (spec buna izin veriyor).
- Tablette 460 pt'lik telefon sütunu ortalanır.
- Güvenli alan `SafeScreen._apply_safe_rect` ile uygulanır; `MenuScreen` yalnızca `Page.MENU` için kenar boşluklarını
  yeniden hesaplar.

## 19. Yerelleştirme
13 yeni `OS35_*` anahtarı EN ve TR olarak eklendi. Mevcut anahtarlar (`MENU_TAGLINE`, `HOME_LEVEL`, `HOME_XP`,
`HOME_GAME_MODES`, `HOME_DAILY`, `HOME_DAILY_DESC`, `PROG_MISSIONS`, `ACTION_PLAY` …) yeniden kullanıldı.
Türkçe metinler: "Hızlı Refleks Oyunları", "Kişisel Rekor", "En İyi Skor", "Günlük Seri" ve "%d Gün".
İngilizcede tekil/çoğul ayrımı var ("1 Day" / "3 Days").

## 20. Değişen Dosyalar
- `ui/home/home_view.gd` (yeni)
- `ui/menu_screen.gd`: `_build_menu` yerine HomeView kullanılıyor; `_fit_home` ve `_apply_safe_rect` eklendi; ölü
  `_build_progress_header` kaldırıldı.
- `ui/components/premium/premium_backdrop.gd`: `home` varyantı.
- `ui/design_system/arena_premium_theme.gd`: `HOME_ASSET_DIR`, `HOME_ASSETS` ve `texture()` HOME dalı.
- `assets/home/*.svg` ve `LICENSE.md` (yeni).
- `i18n/en.po`, `i18n/tr.po`.
- `tests/os35_home.gd`, `tests/os35_capture.gd` ve `.tscn` (yeni); kayıtlar `tests/smoke.gd` ve `tests/run.sh` içinde.

Aynı çalışma ağacında OS-35'ten önce yapılan, henüz commit edilmemiş başka değişiklikler de var: Shop sekmesinin
Customize'a yönlendirilmesi ve premium SC satın alma sayfası (`services/scene_router.gd`, `ui/cosmetics/*`,
`assets/customize/sc_*.svg`, `tests/os33_*`).

## 21. Testler
`tests/os35_home.gd` 41 kontrolün tamamını geçti (`smoke.tscn -- os35`). Kapsam:
- Alev kuralı: 0, 3, 9 ve 150 gün.
- Daily: available, in_progress ve completed.
- Personal Best: yeni oyuncu, mevcut rekor, mod ve süre ayrımı.
- Bütün `HOME_ASSETS` dokularının yüklenmesi.
- EN/TR çeviri tamlığı ve örnek metinler.
- Başlık seviye/XP, XP çubuğu, cüzdan bakiyesi ve avatar.
- Personal Best ve Streak kartları, alev sayısı.
- Yeni oyuncu görünümü ("—", "0 Days").
- Tamamlanmış Daily; Home açılınca ilerleme ve bakiyenin değişmemesi.
- Misafir, oturum açmış ve çevrimdışı durumlar.
- Banner açık ve Remove Ads.
- 3 boyut × 2 dil yerleşimi; uzun ekranda boş bant kalmaması.
- Alt menüde Home seçili.
- Çift dokunuş kilidi.
- Gezinme: Game Modes, Missions, Daily, Avatar, Personal Best, cüzdan "+" (SC sayfası) ve Play (gameplay).

`./tests/run.sh` sonuçları:
- `smoke`: 7 hata. Bunlar daha önceden bilinen oyun sonu (game over / Play Again) hatalarıdır ve Home ile ilgili değildir.
  `run.sh` `set -e` ile ilk hatada durduğu için kalan paketler aynı sırayla ayrıca koşturuldu.
- Geçenler: `ui_redesign` (Home illüstrasyon taşması düzeltildikten sonra), `os30`, `os31`, `os33`, `os34`, `os35`,
  `matrix`, `feedback`, `sessions` ve os09–os16, os18, os22–os28 `--script` testlerinin geneli.
- `reload`: "ikinci Godot süreci" kontrolleri `smoke` çıktısına bağlıdır; smoke ayrıca koşturulunca çalışmadı.
- `os09_daily`: "midnight" kontrolü 1 hata verdi; zaman/tarih duyarlı bir test ve dokunulan kod yolunda değil.
- `os17_purchases`, `os19_competition`, `os20_ranked`, `os21_daily`: `--script` modunda autoload tanımlayıcıları
  (`SaveService`, `SceneRouter`) bulunamadığı için derlenmiyor. Bu OS-35'ten bağımsız, `os29` ile aynı türden bir sorun.

## 22. Performans
Home bir kez kurulur ve çizim döngüsünde iş yapmaz. Kartlar mevcut shader yüzeylerini kullanır. `fit_height` yalnızca
kaydırma alanı yeniden boyutlandığında ertelenmiş olarak çağrılır. `CosmeticService.changed` bağlantısı, düğüm serbest
bırakıldıktan sonra `is_instance_valid` ile korunur.
Ayrı bir FPS ölçümü yapılmadı.

## 23. Görsel Karşılaştırma
`artifacts/os35/visual_comparison.png` üç paneli yan yana gösterir: referans | önce | sonra (390×844).
İşlenmiş ekran görüntüleri incelendi:
- Bölüm sırası, kart çiftleri, renk dili ve alt menü referansla eşleşiyor.
- Logo ve kartlar referans oranlarına yakın.

Benzerlik yüzdesi verilmiyor ve "piksel-mükemmel" iddia edilmiyor.

## 24. Kalan Farklar
- Play başlığı referanstaki kadar belirgin italik görünmüyor; kullanılan yazı tipi italik varyantı sınırlı.
- Avatar varsayılan gülen yüz; referanstaki avatar oyuncunun donanımına bağlı.
- Daily ilerlemesi "1 / 3" değil "0 / 1" (§10).
- Alevler 5 değil 7 (milestone 7; §12).
- Personal Best kartında ek bir mod satırı var ("Classic · 1s"); farklı modların karışmaması için bilinçli olarak eklendi.
- Referanstaki parlama ve parıltı efektleri daha yoğun; arka plan huzmeleri referanstan daha belirgin.
- Ekran görüntülerinde SC bakiyesi gerçek test verisi olan 20 SC; referanstaki 307 sabit olarak yazılmadı.

## 25. Bilinen Sınırlamalar
- **Android fiziksel cihaz testi: NOT RUN.** Yalnızca derleme ve Samsung A53'e kurulum yapıldı; ekranda elle doğrulama
  bu rapora dahil değil.
- **iOS fiziksel cihaz / simülatör testi: NOT RUN.**
- Oturum açmış görünüm misafirle aynı; Home verileri yereldir ve hesap değişimi yerel kayıt üzerinden yansır. Hesap
  değişimi ve senkronizasyon için ayrı bir sunucu senaryosu çalıştırılmadı.
- Banner ekran görüntüsü yalnızca rezerve alanı gösterir.
- `tests/os29_shop_preview.gd`, `--script` modunda HEAD'de de bulunan derleme hatasıyla çalışmıyor (bu işten bağımsız).
- Fikstür verileri yalnızca `tests/` altında ve geçici kayıt dosyalarında kullanılır; üretim koduna girmez.
