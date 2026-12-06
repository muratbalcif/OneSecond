# OS-39 — AdMob Kurulum ve Yayın Rehberi

Bu belge yayın için gereken ayarları anlatır; **kendi başına deploy yetkisi vermez**. Production adımları sahibi tarafından elle uygulanır.

## 1. AdMob Console

| Alan | Değer |
|---|---|
| Uygulama | Reflex Rush (Android), App ID `ca-app-pub-9057596586284356~9185305890` |
| Rewarded birimi | `ca-app-pub-9057596586284356/2619897546` |
| Interstitial birimi | `ca-app-pub-9057596586284356/8039745182` |
| Banner birimi (adaptive) | `ca-app-pub-9057596586284356/1905581670` |

### Rewarded birimi ayarları

- **Ödül:** `1 SC`. Değer önemsiz; gerçek miktarı sunucu belirler (Shop +25, Günlük +50). Konsoldaki sayı değişse bile ödeme değişmez.
- **Server-side verification:** Açık.
  - **Callback URL:** `https://reflexrush-api.mzgstudio.com/api/v1/monetization/admob/ssv`
  - Kaydederken AdMob bir doğrulama isteği gönderir. Bu istekte `user_id` / `custom_data` yoktur; sunucu `200 {status: "VERIFIED_PING"}` döner ve ödül vermez.
- Rewarded birimi tek; mağaza, günlük bonus, devam etme ve skoru ikiye katlama aynı birimi kullanır. Yerleşim (placement) istemcide ayrılır.

### Gizlilik ve mesajlar (UMP)

- **Privacy & messaging → GDPR** mesajı yayımlanmış olmalı (EEA/UK). Uygulama açılışta onay bilgisini UMP'den alır. Onay gelmeden hiçbir reklam isteği yapılmaz (`ConsentService.ads_may_be_requested`).
- **Ayarlar → Gizlilik seçenekleri** butonu UMP'nin `showPrivacyOptionsForm` formunu açar. Buton yalnız UMP "gerekli" dediğinde etkindir.
- **US state regulations** mesajı isteğe bağlıdır.
- Hedef kitle `adult` olarak ayarlı (`audience_classification`). Çocuklara yönelik yayında bu değer ve COPPA/TFUA etiketleri yeniden ele alınmalı.

### Diğer

- **Test cihazları:** Geliştiricinin telefonunu **AdMob → Settings → Test devices** listesine ekleyin. Release derlemesi gerçek reklam gösterdiğinde kendi tıklamanız geçersiz trafik sayılmaz.
- **app-ads.txt:** Geliştirici web sitesinde (`mzgstudio.com/app-ads.txt`) şu satır olmalı:
  `google.com, pub-9057596586284356, DIRECT, f08c47fec0942fa0`

## 2. Test ve production reklam kimlikleri

`data/monetization/ad_config.tres`:

| Derleme | Kullanılan birim |
|---|---|
| Debug (`OS.is_debug_build()`) | **Her zaman** Google'ın genel test birimleri |
| Release, `test_ads_enabled = true` | Test birimleri |
| Release, `production_ads_enabled = true` **ve** `test_ads_enabled = false` (şu anki değer, 2026-12-06) | Yukarıdaki gerçek birimler |

Gerçek reklamlar 2026-12-06'da açıldı (`test_ads_enabled = false`, `production_ads_enabled = true`). `tests/os12_products.gd` artık bu değerleri ve dört kimliğin Reflex Rush yayıncı hesabına ait olduğunu kontrol ediyor. Geri dönmek için iki değeri tersine çevirin ve bu testi güncelleyin.

## 3. Backend bayrakları ve ortam değişkenleri

| Bayrak / değişken | Değer | Anlamı |
|---|---|---|
| `FEATURE_REWARDED_ADS` | `true` | `GET /api/v1/monetization/rewards/:requestId` ödül durumu (istemci yoklaması ve kurtarma) |
| `FEATURE_ADMOB_SSV` | `true` | `GET /api/v1/monetization/admob/ssv` imzalı callback ve ödül verme |
| `FEATURE_REWARDED_CONTINUE` | `true` | Sonuç ekranında reklamla devam |
| `FEATURE_REWARDED_DOUBLE_SCORE` | `true` | Sonuç ekranında reklamla skoru ikiye katlama |
| `FEATURE_SOFT_CURRENCY` | `true` | Sunucu cüzdanı; ödül sonrası bakiye yenileme |
| `ADMOB_SSV_AD_UNITS` | `2619897546` (önerilir) | İsteğe bağlı izin listesi: yalnız bu rewarded biriminin callback'leri kabul edilir. Boşsa her birim kabul edilir. |

Yeni migration **yok**. `RewardedAdGrant` tablosu `20261130120000_monetization_foundation` ile zaten var.

Sunucu `https://www.gstatic.com/admob/reward/verifier-keys.json` adresine giden HTTPS erişimine ihtiyaç duyar. Anahtarlar 24 saat önbellekte tutulur. Tanınmayan bir anahtar kimliği geldiğinde en fazla dakikada bir yeniden çekilir (anahtar rotasyonu).

## 4. Deploy komutları (elle; otomatik deploy yapılmadı)

### Backend

`OS25_PRODUCTION_RUNBOOK.md` akışı:

```bash
cd /opt/reflexrush/infra/production
umask 077
BACKUP_DIR=/var/backups/reflexrush RETENTION_DAYS=14 ./backup.sh
bash deploy.sh --apply
curl -fsS https://reflexrush-api.mzgstudio.com/api/v1/health/ready
```

Bayrakları `.env` dosyasına ekleyip API'yi yeniden başlatın. Ardından SSV uç noktasının ayakta olduğunu kontrol edin (imzasız istek `400 SSV_MALFORMED` döner):

```bash
curl -s "https://reflexrush-api.mzgstudio.com/api/v1/monetization/admob/ssv?x=1"
```

### Android eklentisi ve AAB

AAR bu çalışmada yeniden derlendi. Kotlin kaynağı değişirse tekrar derleyin:

```bash
plugins/monetization/android/build_plugin.sh
```

Yayın AAB'si için:
1. `export_presets.cfg` içinde `version/code`'u artırın.
2. Gerekirse `gradle_build/export_format=1` (AAB) yapın.
3. Derleyin:

```bash
godot --headless --path . --export-release "Android" export/reflex-rush.aab
```

## 5. Cihaz test listesi

| # | Test | Beklenen |
|---|---|---|
| 1 | İlk açılış (EEA VPN veya UMP debug coğrafyası) | UMP formu çıkar. Onaydan önce reklam isteği yok (`[ADS]` logunda `request` yok). |
| 2 | Ayarlar → Gizlilik seçenekleri | Form açılır; onay geri çekilince reklamlar durur. |
| 3 | Home / Modes / Profile / Challenges | Alt kısımda adaptive banner. İçerik banner'ın üstünde biter; gezinme çubuğunun altına girmez. |
| 4 | Oyun içi, sonuç, shop, ranked, ayarlar | Banner yok. |
| 5 | Classic'te 1. ve 2. oyun | Interstitial yok. |
| 6 | 3. oyun sonucu | 1,2 sn sonra interstitial. Kapanınca müzik geri gelir, butonlar çalışır. |
| 7 | 120 sn içinde 6. oyun | Interstitial yok (bekleme süresi). |
| 8 | Ranked / Duel / Daily / AI Battle sonucu | Interstitial, devam ve skor x2 yok. |
| 9 | Remove Ads veya Supporter Pack satın alınmış hesap | Banner ve interstitial yok; ödüllü reklamlar (isteğe bağlı) çalışır. |
| 10 | Sonuçta "Reklamla devam" | Bir kez kullanılır; tekrar teklif edilmez. Skor x2 de bir kez. |
| 11 | Shop → Ücretsiz SC (giriş yapılmış) | Reklam sonrası "Ödülün doğrulanıyor…", birkaç saniye içinde +25 SC ve bakiye güncellenir. |
| 12 | Shop → Günlük Bonus | +50 SC, günde bir kez. |
| 13 | Günde 5 para ödülünden sonra | "Yarın tekrar gel"; sunucu da `LIMIT_REACHED` döner. |
| 14 | Reklamı erken kapat | "Reklam erken kapatıldı" mesajı; ödül yok. |
| 15 | Uçak modunda Shop | "Şu anda reklam yok. Tekrar Dene'ye dokun." Ağ gelince Tekrar Dene reklamı yükler. |
| 16 | Ödül sonrası uygulamayı hemen kapat, tekrar aç | Bekleyen SSV ödülü açılışta / öne gelişte yoklanır ve bakiye gelir (kurtarma). |
| 17 | Reklam sırasında arka plana al, geri dön | Oyun donmaz, dokunmalar çalışır, müzik geri gelir. |
| 18 | `adb logcat \| grep -E "\[ADS\]\|\[IAP\]"` | request / load / impression / completed / reward_* olayları görünür. |
