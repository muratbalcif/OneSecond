# OS-39 — Production Reklam Tamamlama: Uygulama Raporu

Tarih: 2026-12-06 · Deploy **yapılmadı**, commit **yapılmadı**. Kurulum ve yayın adımları: `OS39_ADMOB_SETUP.md`.

Mevcut mimari korundu ve tamamlandı: AdMob + UMP köprüsü, `MonetizationService`, `RewardedAdService`, `AdFrequencyPolicy`, `BannerController`, `FullscreenCoordinator`, ödül işlem deposu.

## 1. Bulunan hatalar (önce vardı)

| # | Hata | Etki | Düzeltme |
|---|---|---|---|
| 1 | Giriş yapılmışken `rewarded_ads` profili `""`, istekler `"local-profile"` taşıyordu | **Giriş yapmış her oyuncu için** devam, skor x2 ve shop bonusu sessizce reddediliyordu | Profil ve istekler aynı kimliği kullanıyor (`_active_profile_id()`: çevrimiçi oyuncu kimliği, çevrimdışı `local-profile`) |
| 2 | `_valid_reward_request` içinde `DAILY_BONUS` dalı `return true` demiyordu | Günlük bonus hiçbir zaman geçerli değildi; arayüzü de yoktu | `return true` eklendi; Shop SC sayfasına "Günlük Bonus" kartı eklendi |
| 3 | Backend SSV uç noktası her zaman `503` dönüyordu | Çevrimiçi oyuncu reklamdan SC alamıyordu (yerel ödül çevrimiçi hesapta bilerek kapalı) | Tam AdMob SSV doğrulaması ve ödül verme (bölüm 3) |
| 4 | Reklamla devam / x2 yalnız arayüzde mod kontrolü yapıyordu | Servis doğrudan çağrılırsa rekabetçi modda da çalışabilirdi | Servis düzeyinde izin listesi (`ResultSession.CONTINUE_MODES`) |
| 5 | Interstitial engelleme listesi (denylist) `ai_battle` ve bilinmeyen modları kapsamıyordu; günlük görev Classic olarak sayılıyordu | Rekabetçi akıştan sonra interstitial çıkabilirdi | İzin listesi: classic, survival, extreme, category_master, marathon. Günlük görev `daily` sayılıyor. |
| 6 | Sonuç ekranındaki reklam kartı açılışta hazır değilse kalıcı olarak "kullanılamıyor" kalıyordu | Reklam sonradan yüklense bile teklif kayboluyordu | Kartlar reklam olaylarını dinliyor; yükleniyor / hazır / dokun-tekrar-dene durumları |
| 7 | Yeniden deneme hakkı bitince reklam bir daha yüklenmiyordu; banner hiç yeniden denenmiyordu | Uzun oturumda reklamsız kalma | Öne gelişte yeniden deneme hakkı sıfırlanıyor ve eksikler yükleniyor; banner da üstel yeniden deneniyor |
| 8 | AdMob ödülü kapanma callback'inden hemen sonra bildirirse ödül kayboluyordu | Bazı cihazlarda izlenen reklamın ödülü verilmiyordu | 0,75 sn tolerans: kapanmadan sonra gelen ödül de kabul ediliyor |
| 9 | Banner için sabit 100 birim ayrılıyordu; native banner gezinme çubuğunu hesaba katmıyordu | Adaptive banner içeriğin ya da sistem çubuğunun üstüne binebiliyordu | Native taraf gerçek adaptive yüksekliği + alt sistem çubuğu payını bildiriyor; düzen bunu ayırıyor; konteyner inset kadar yukarı itiliyor |

## 2. Spesifikasyon karşılığı

| Gereksinim | Durum |
|---|---|
| Home, Modes, Profile, Challenges'ta adaptive banner | ✅ `AdPlacementPolicy` (main_menu home, mode_selection, progression dashboard/daily/missions/weekly/profile). Yükseklik native'den; safe-area/nav-bar payı var. |
| 3 oyunda bir interstitial, 120 sn bekleme, ilk 2 oyun reklamsız | ✅ Testle doğrulandı: 3., 6. ve 9. oyunda; 119 sn'de yok, 121 sn'de var |
| Devam / skor x2, yerel koşu başına bir kez | ✅ `source_run_id` başına bir işlem; giriş yapmışken de çalışıyor (hata 1) |
| Shop bonusu +25 SC, günlük bonus +50 SC, ortak günlük limit 5 | ✅ İstemcide `currency_reward_daily_limit = 5`; sunucuda aynı kural |
| Rekabetçi modlarda oyun reklamı, devam, çarpan yok | ✅ İzin listeleri (hata 4–5) |
| Remove Ads / Supporter Pack | ✅ İkisi de `entitlement_remove_ads` veriyor; banner ve interstitial kapanıyor, isteğe bağlı ödüllü reklamlar açık kalıyor |
| SSV imza doğrulama, tekrar oynatma koruması, idempotent ödül, kurtarma | ✅ Bölüm 3 |
| Preload, retry, yaşam döngüsü, tam ekran koordinasyonu, ses, zamanlayıcı, girdi | ✅ Öne gelişte yeniden deneme; geç ödül toleransı; `FullscreenCoordinator` tek tam ekran; müzik reklamda susturulup sonra geri geliyor; arka plana alınınca bekleyen istek iptal (`cancel_active`); reklamlar yalnız sonuç/shop ekranlarında, oyun turunda hiç değil |
| UMP onayı, gizlilik seçenekleri, test/production kimlikleri, safe-area | ✅ Var olan UMP akışı. Ayarlar'da gizlilik seçenekleri. Debug derleme her zaman test kimliği. Production geçişi tek ayar (bkz. kurulum belgesi §2). |
| Reklamlar gezinmeyi ve oyunu engellemez | ✅ Interstitial yalnız sonuç sunulduktan 1,2 sn sonra; oyun turu ya da satın alma sürerken tam ekran açılamaz; banner konteyneri dokunma yakalamıyor |
| Yerelleştirilmiş yükleniyor / kullanılamıyor / tekrar dene | ✅ Shop ve sonuç ekranında; ayrıca "ödülün doğrulanıyor" (EN/TR) |
| Android eklentisi ve AAB bağımlılıkları | ✅ Bölüm 5 |
| Analytics | ✅ `AdAnalytics`: request, blocked, load, load_failed, impression, show_failed, completed, reward_earned/granted/pending/refused (`[ADS]` logu ve `event_logged` sinyali) |

## 3. AdMob SSV (backend)

Yeni dosya: `backend/src/monetization/admob-ssv.ts`. Değişen: `monetization.module.ts`, `config.ts`.

**Callback** (`GET /api/v1/monetization/admob/ssv`):

1. Ham sorgu dizesi `&signature=` öncesinden kesiliyor; Google tam olarak bu baytları imzalıyor.
2. Google'ın açık anahtarı `key_id` ile bulunuyor (24 saat önbellek; tanınmayan anahtarda bir kez yeniden çekme).
3. ECDSA P-256 / SHA-256 (DER, base64url) doğrulanıyor. Geçersiz imza → `403`.
4. AdMob'un doğrulama ping'i (`user_id` ve `custom_data` yok) ödülsüz `200` alıyor.
5. 3 günden eski callback, kayıtsız ad unit (isteğe bağlı izin listesi) ve geçersiz kullanıcı kimliği reddediliyor.
6. `custom_data = v1|<shop_bonus|daily_bonus>|<request_id>`. **Miktar sunucuda:** 25 / 50. Konsol ya da istemci miktarı değiştiremez.
7. Serializable işlemde ve cüzdan kilitliyken:
   - **Tekrar oynatma koruması:** aynı `transaction_id` ya da aynı `request_id` → idempotent `duplicate`. Başka bir ödüle bağlıysa `409`.
   - **Limitler:** günlük bonus günde 1, para ödülleri toplamda günde 5. Aşılırsa `LIMIT_REACHED` kaydı ve `200`; AdMob yeniden denemez.
   - **Ödül:** `RewardedAdGrant` GRANTED + `CurrencyTransaction ad:<request_id>` + cüzdan artışı. Aynı anda gelen iki callback'te P2002 hatası `duplicate`'e çevriliyor.

**Durum** (`GET /api/v1/monetization/rewards/:requestId`, kimlik doğrulamalı): `PENDING`, `GRANTED` ya da `LIMIT_REACHED`, ayrıca cüzdan bakiyesi.

**İstemci akışı:**

1. Çevrimiçi para ödülünde native gösterime SSV seçenekleri ekleniyor: `user_id` = oyuncu kimliği, `custom_data` yukarıdaki biçimde (yeni Kotlin `showRewardedSsv`).
2. Ödül kazanılınca yerelde **hiç SC verilmiyor**. İşlem `SSV_PENDING` olarak işaretleniyor ve UI "Ödülün doğrulanıyor…" gösteriyor.
3. İstemci sunucuyu yokluyor: 2 sn arayla 10 deneme. GRANTED gelince cüzdanı yeniliyor ve `reward_finished(true)` yayıyor.
4. **Kurtarma:** bekleyen SSV ödülleri açılışta, girişte ve uygulama öne gelince yeniden yoklanıyor.
5. AAR eskiyse (`showRewardedSsv` yok) çevrimiçi para ödülü hiç başlatılmıyor; doğrulanamayan reklam izletilmiyor.

Çevrimdışı oyuncu: önceki gibi yerel defter (`CosmeticService.grant_monetization_reward`, idempotent işlem kimliği).

## 4. Değişen / eklenen dosyalar

- **Backend:**
  - `src/monetization/admob-ssv.ts` (yeni)
  - `src/monetization/monetization.module.ts`
  - `src/config/config.ts` (`ADMOB_SSV_AD_UNITS`)
  - `test/admob-ssv.test.cjs` (yeni)
  - `test/monetization.test.cjs`: SSV artık async; aynı bayrak kontrolü `rejects` ile
- **Native:** `plugins/.../OneSecondMonetizationPlugin.kt`:
  - `showRewardedSsv`
  - `bannerHeightPx`
  - banner konteynerine alt inset
- **AAR:** `addons/onesecond_ads/bin/onesecond-monetization-release.aar` yeniden derlendi.
- **İstemci:**
  - `services/monetization/`: `monetization_service.gd`, `rewarded_ad_service.gd`, `admob_ad_provider.gd`, `ad_provider.gd`, `banner_controller.gd`, `ad_placement_policy.gd`, `ad_frequency_policy.gd`, `ad_analytics.gd` (yeni)
  - Ödül ayarı: `core/monetization/reward_config.gd`, `data/monetization/reward_config.tres` (`currency_reward_daily_limit = 5`, `shop_bonus_daily_limit = 5`)
  - Arayüz: `ui/cosmetics/shop_screen.gd`, `ui/menu_screen.gd`, `ui/result/game_result_layout.gd`
  - Koşu kaydı: `ui/gameplay_screen.gd`, `services/result_session_service.gd`
- **Çeviriler (EN/TR, yalnız ekleme):** `ADS_DAILY_BONUS`, `ADS_DAILY_BONUS_READY`, `ADS_DAILY_BONUS_CLAIMED`, `ADS_RETRY`, `ADS_UNAVAILABLE_RETRY`, `ADS_TAP_TO_RETRY`, `ADS_VERIFYING_REWARD`
- **Testler:** `tests/os48_ads_completion.gd` (yeni); `tests/smoke.gd` ve `tests/run.sh`'a birer satır.

Kayıt biçimi değişmedi. Ödül işlem deposu şeması aynı (`verification_status` zaten serbest metin). Yeni migration yok.

## 5. Paketleme

- AAR yeniden derlendi (`build_plugin.sh`, BUILD SUCCESSFUL).
- `addons/onesecond_ads/ads_export.gd` bağımlılıkları:
  - `play-services-ads:24.7.0`
  - `user-messaging-platform:3.2.0`
  - `billingclient:billing:9.1.0`
- Manifestte AdMob App ID meta-data'sı export eklentisinden geliyor.
- Release APK doğrulaması: bölüm 6.

## 6. Testler

**Backend (`node --test test/*.test.cjs`): 71/71.** Yeni `admob-ssv.test.cjs` 7 test. Gerçek bir P-256 anahtarıyla imzalanmış callback'lerle şunları sınıyor:

- İmza doğrulama; değiştirilmiş mesajın, bilinmeyen anahtarın, süresi dolmuş callback'in ve geçersiz kullanıcının reddi.
- Anahtar rotasyonu.
- Ödülün bir kez verilmesi; aynı callback'in tekrarında `duplicate`, başka ödüle bağlı işlemde `409`.
- Günlük bonus 1 + toplam 5 limiti.
- Durum uç noktası: önce `PENDING`, sonra `GRANTED`.

**İstemci:**

- **Yeni `os48_ads_completion`: 18/18.**
  - Interstitial 3/6/9. oyunda; 120 sn bekleme.
  - Rekabetçi modlarda interstitial / devam / x2 yok; rekabetçi koşular sayaca eklenmiyor.
  - Günlük bonus bir kez; shop + günlük toplam 5; istemci miktarı değiştiremiyor.
  - Çevrimiçi ödül SSV bekliyor ve bir kez kapanıyor; kapanmadan sonra gelen ödül kaybolmuyor.
  - Giriş yapmış oyuncunun profili (**regresyon**).
  - Analytics olayları; native banner yüksekliği; EN/TR metinleri.
- **Reklam paketleri:**

  | Test | Sonuç |
  |---|---|
  | os12_ad_frequency | 31/31 |
  | os12_ad_provider | 12/12 |
  | os12_admob_provider | 9/9 |
  | os12_consent | 15/15 |
  | os12_reward_transactions | 21/21 |
  | os12_reward_economy | 9/9 |
  | os12_monetization_service | 4/4 |
  | os12_ui | 4/4 |
  | os14_os15_ads | 40/40 |
  | os25_ads_placement | PASS |
  | os27_result_session | 45/45 |
  | os09_domain | 72/72 |

- **Ekran paketleri:** os43 sonuçlar 26/26, os35 home 42/42, os44 14/14, os45 20/20, os47 IAP geçti.
- **Tam paket (`./tests/run.sh`):** smoke **718 PASS / 7 FAIL**. Bu sayılar önceki ölçümle birebir aynı; 7 hatanın hepsi daha önce de vardı (oyun sonu `ACTION_RESTART`, Survival "Play Again" vb.). `run.sh` smoke adımında durduğu için sonraki adımlar yukarıda tek tek çalıştırıldı.

**Release derlemesi** (scratchpad'e; `export/` dosyalarına dokunulmadı):
- exit 0.
- dex'te `showRewardedSsv`, `bannerHeightPx`, `ServerSideVerificationOptions`, UMP, MobileAds ve BillingClient var.
- Manifestte `com.google.android.gms.ads.APPLICATION_ID = ca-app-pub-9057596586284356~9185305890`, `AD_ID` izni ve plugin v2 kaydı var.

## 7. Kalan engeller (cihaz / iOS)

1. **Gerçek cihaz testi yapılmadı.** `OS39_ADMOB_SETUP.md` §5'teki 18 maddelik liste elle denenmeli; özellikle UMP formu, banner ile gezinme çubuğu hizası ve geç ödül.
2. **SSV uçtan uca doğrulanamadı.** Backend deploy edilmeden, bayraklar (`FEATURE_ADMOB_SSV`, `FEATURE_REWARDED_ADS`) açılmadan ve AdMob konsolunda callback URL'si girilmeden çevrimiçi oyuncu reklamdan SC alamaz. İstemci bu durumda "doğrulanıyor" der; ödül sonradan kurtarma yoklamasıyla gelir. Deploy yapılmadı.
3. **Production reklam kimlikleri kapalı.** Repo varsayılanı test birimleri (`os12_products` bunu bilerek koruyor). Yayın derlemesinde `test_ads_enabled=false`, `production_ads_enabled=true` yapılmalı. Geliştirici telefonu AdMob'da test cihazı olarak eklenmeli.
4. **Remote analytics yok.** Firebase Analytics SDK pakette değil (yalnız `firebase-common`). `AdAnalytics` olayları logcat'e yazıyor ve `event_logged` sinyaliyle yayıyor; uzak bir hedefe bağlamak ayrı bir iş.
5. **iOS:** AdMob/UMP iOS köprüsü yok. iOS'ta `DisabledAdProvider` çalışıyor (reklam yok, ödüllü butonlar "kullanılamıyor"). iOS için GoogleMobileAds + UMP eklentisi, `GADApplicationIdentifier`, `SKAdNetworkItems` ve ATT izni gerekir.
6. **Sürüm kodu:** Play'e yüklemek için `version/code` 8'den artırılmalı.
