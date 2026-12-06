# IAP "Satın alma kullanılamıyor" Düzeltmesi — Rapor

Tarih: 2026-12-06 · Production deploy **yapılmadı**, commit **yapılmadı**, sürüm kodu değiştirilmedi.

## 1. Gerçek kök neden

Sorun Android paketlemesinde değil, GDScript tarafında bir **başlatma sırası hatasıydı**:

1. `MonetizationService._ready()` açılışta `purchases.query_catalog()` çağırıyordu.
2. `PurchaseService.query_catalog()` ise `provider.is_available()` false ise hiçbir şey yapmadan dönüyordu. O anda Play Billing henüz bağlanmamıştı (`store_ready = false`), yani koşul hep false'tu.
3. Bu yüzden 8 ürün kimliği `AndroidPurchaseProvider._catalog_ids` içine **hiç yazılmadı**.
4. Billing birkaç yüz ms sonra bağlandığında `_on_connected()` yalnızca `_catalog_ids` boş değilse sorgu yapıyordu. Liste boş olduğu için `queryProductDetailsAsync` **hiç çağrılmadı**.
5. `products_ready` sonsuza kadar false kaldı → `purchases_enabled` false → mağaza "Mağaza satın alımları şu anda kullanılamıyor" gösterdi ve tüm fiyatlar "Kullanılamıyor" oldu.

Aynı akışı ağırlaştıran ikincil hatalar:

| Hata | Etki |
|---|---|
| `_on_connected` / `_on_disconnected` / billing hatası servise haber vermiyordu | Hazır olma durumu yalnız ürün yanıtında yeniden hesaplanıyordu |
| `_on_catalog_changed` boş ürün listesinde erken dönüyordu | Boş yanıt = kalıcı "CONNECTING", mesaj yok, yeniden deneme yok |
| Billing kurulum hatası (`BILLING_UNAVAILABLE` vb.) sonrası yeniden deneme yoktu | Tek bir geçici hata oturum boyunca mağazayı kapatıyordu |
| Uygulama öne gelince billing yeniden kontrol edilmiyordu | Arka plandan dönüşte kopuk bağlantı kalıcıydı |
| Satın alma sürerken mesaj "kullanılamıyor"du | `PURCHASING` sırasında yanlış durum metni |
| Ekranda tek genel mesaj vardı | Gerçek nedeni ayırt etmek imkânsızdı |

## 2. Doğrulanan (sorun olmayan) kısımlar

- **Plugin kaydı:** AAR manifestinde `org.godotengine.plugin.v2.OneSecondMonetization` → `com.mzglabs.onesecond.monetization.OneSecondMonetizationPlugin`. `getPluginName()` = `OneSecondMonetization`, GDScript'teki `SINGLETON` ile aynı.
- **AAR dahil etme:** `addons/onesecond_ads` EditorExportPlugin AAR'ı (`onesecond-monetization-release.aar`) ve `com.android.billingclient:billing:9.1.0` bağımlılığını Gradle export'a ekliyor. Eklenti `project.godot`'ta etkin ve `use_gradle_build=true`.
- **AAR güncel:** `classes.jar` içinde `PlayBillingBridge` var ve Kotlin kaynağındaki tüm sinyaller mevcut.
- **Release AAB (`export/reflex-rush.aab`, 5 Aralık):**
  - dex'te `PlayBillingBridge`, `queryStoreProducts`, `startBillingConnection` ve `com.android.billingclient.api.BillingClient` var.
  - Manifestte `com.android.vending.BILLING`, plugin v2 meta-data'sı ve `ProxyBillingActivity` var.
- **Cihaz logu (RFCW10JVPQH):** `GodotPluginRegistry: Completed initialization for Godot plugin OneSecondMonetization`. Singleton cihazda gerçekten kayıtlı.
- **Kullanıcı adıyla giriş:** `login_username` / `register_username` → `_complete_custom_token_login` → `/auth/bootstrap` ve `/auth/me`. İkisi de `id` döndürüyor (`format()` → `id: row.id`). `OnlineService.player` dolu geliyor ve `changed` sinyali `_update_active_profile` → hazır olma hesabını tetikliyor.
- **Ürün kimlikleri:** İstemci kataloğundaki 8 kimlik `backend/src/monetization/product-registry.ts` ile birebir aynı (artık testle de doğrulanıyor).
- **Fiyatlar:** Yalnızca Google Play `ProductDetails.formattedPrice` gösteriliyor. Sabit fiyat yok; fiyatsız ürün `AVAILABLE` sayılmıyor.

## 3. Yapılan değişiklikler

### `services/monetization/purchase_provider.gd`
- `readiness_changed` sinyali eklendi.
- `last_error` (son mağaza hata kodu) eklendi.
- `refresh()` eklendi; varsayılanı boş.

### `services/monetization/purchase_service.gd`
- `query_catalog()` artık yerel mağazası olan sağlayıcıya (`supports_store()`) kimlikleri billing bağlanmadan da iletiyor.
- Sağlayıcı kimlikleri saklıyor ve bağlanınca sorguluyor. **Kök neden düzeltmesi budur.**
- Mock ve devre dışı sağlayıcıların davranışı değişmedi.

### `services/monetization/android_purchase_provider.gd`
- Bağlanma, kopma, kurulum hatası, ürün yanıtı ve sorgu hatası durumlarının her biri `store_ready`, `products_ready` ve `last_error`'u güncelliyor ve `readiness_changed` yayıyor.
- **Boş ürün yanıtı:**
  - `NO_PRODUCTS` olarak kaydediliyor ve hangi kimliklerin dönmediği loglanıyor.
  - Kalıcı kapanma yok; otomatik yeniden deneniyor.
- **Otomatik yeniden deneme:** üstel bekleme (1, 2, 4, 8, 16, 32 sn; en fazla 6). Başarılı fiyat yanıtında sayaç sıfırlanıyor.
- `refresh()`:
  - Billing bağlı değilse yeniden bağlanıyor.
  - Bağlıysa ve ürün yoksa yeniden sorguluyor.
  - Çağrıldığı yerler: uygulama öne gelince ve "Tekrar Dene" butonu.
- `_query_in_flight` aynı anda iki sorgu gitmesini engelliyor.
- `[IAP]` önekli tanılama logları eklendi. `adb logcat | grep IAP` ile izlenebiliyor:
  - billing bağlanma ve kopma
  - kurulum hata kodu
  - dönen, fiyatlı ve eksik ürün sayıları
  - yeniden deneme planı

### `services/monetization/monetization_service.gd`
- **Başlatma sırası:** sağlayıcı oluşturuluyor (sinyalleri `_init` içinde bağlı) → `PurchaseService` ve tüm dinleyiciler bağlanıyor → katalog kimlikleri veriliyor → **en son** `initialize()` (billing bağlantısı başlıyor).
- `products_loaded`'a çift bağlantı kaldırıldı; artık yalnız `PurchaseService.catalog_changed` üzerinden geliyor.
- Hazır olma durumu artık şu her olayda yeniden hesaplanıyor:
  - billing bağlanma, kopma ve hata
  - ürün yanıtı (boş dahil)
  - kimlik doğrulama (`OnlineService.changed`)
  - uygulamanın öne gelmesi
  - manuel yeniden deneme
- **Akış durumu:**
  - Yalnız boşta iken güncelleniyor: `DISABLED`, `CONNECTING`, `LOADING_PRODUCTS`, `READY`, `FAILED`, `COMPLETED`.
  - Süren bir satın alma (`PURCHASING`, `PENDING`, `VERIFYING`, `GRANT_PENDING`) hiçbir zaman kesilmiyor.
- **Yeni API:**
  - `purchase_unavailable_reason()` kesin nedeni döndürüyor: `NO_STORE`, `CONNECTING`, `LOADING_PRODUCTS`, `SIGNED_OUT`, `BUSY` ya da mağazanın kendi kodu (`BILLING_UNAVAILABLE`, `NO_PRODUCTS`, `NETWORK_ERROR`, `DEVELOPER_ERROR`…).
  - `store_status_key()` bu nedenin yerelleştirilmiş mesaj anahtarını veriyor.
  - `store_retryable()` ve `retry_store()` eklendi.
- **Log:** açılışta platform, singleton bulundu mu ve seçilen sağlayıcı. Neden değiştikçe `readiness: enabled/store/products/auth/reason` satırı.
- **`purchases_enabled` sabit değil:** hâlâ billing + fiyatlı ürün + giriş yapmış oyuncu şartına bağlı. Doğrulama atlatılmadı.

### `ui/cosmetics/shop_screen.gd`
- Durum satırı nedene özel mesaj gösteriyor.
- Mağaza ve SC sayfalarına "Tekrar Dene" butonu eklendi; yalnız yeniden denemenin anlamlı olduğu durumlarda görünüyor.
- Satın alma sürerken artık "kullanılamıyor" yerine "işleniyor" yazıyor.

### Çeviriler (`i18n/en.po`, `i18n/tr.po`, yalnız ekleme)

| Anahtar | Mesaj |
|---|---|
| `IAP_RETRY` | Try Again / Tekrar Dene |
| `IAP_ERR_NO_STORE` | Google Play sürümü gerekir |
| `IAP_ERR_SIGNED_OUT` | Satın almak için giriş yap |
| `IAP_ERR_BILLING_UNAVAILABLE` | Google Play'de oturum açık mı, Play Store güncel mi |
| `IAP_ERR_NO_PRODUCTS` | Google Play ürün döndürmedi, biraz sonra dene |
| `IAP_ERR_CONFIG` | `DEVELOPER_ERROR`: uygulamayı Play'den güncelle |
| `IAP_ERR_NETWORK` | Google Play'e ulaşılamıyor |

### Korunanlar (değişmedi)

- Sunucu doğrulaması (`_verify_purchase` → MZG)
- Bekleyen satın alımlar (`_pending_verifications`, `_recover_pending`)
- Geri yükleme
- Cüzdan kredisi (yalnız `GRANTED` durumunda)
- İade/iptal (`purchase_revoked` → yetki yenileme)
- İdempotens (`transaction_id` / `request_id`)
- Kotlin köprüsü ve AAR değişmedi; yeniden derleme gerekmiyor.

## 4. Testler

- **Yeni `tests/os47_iap_availability.gd` (14/14).** Sahte `OneSecondMonetization` köprüsüyle şunları test ediyor:
  - Billing bağlanmadan sorgu yok, bağlanınca 8 ürünün tamamı sorgulanıyor (**regresyon**).
  - `readiness_changed` sinyali.
  - Boş yanıt `NO_PRODUCTS` ve otomatik yeniden deneme.
  - Fiyatlı ürünle mağaza hazır oluyor.
  - Kopma hazır olma durumunu temizliyor.
  - `BILLING_UNAVAILABLE` kodunu koruyup bekleme süresiyle yeniden bağlanıyor.
  - `refresh` yeniden bağlanıyor; yeniden bağlanınca ürünler tekrar sorgulanıyor.
  - Servis nedenleri: `NO_STORE`, `CONNECTING`, `BILLING_UNAVAILABLE` (+ yeniden deneme), `LOADING_PRODUCTS`, `SIGNED_OUT`, giriş sonrası kullanılabilir. Satın alma sürerken akış kesilmiyor.
  - Katalog kimlikleri sunucu kaydıyla aynı.
  - EN/TR mesajlar mevcut.
  - `tests/smoke.gd` ve `tests/run.sh`'a birer satırla eklendi.
- **Satın alma regresyonları:**

  | Test | Sonuç |
  |---|---|
  | os11_purchases | 11/11 |
  | os12_purchase_provider | 10/10 |
  | os12_purchase_service | 13/13 |
  | os12_entitlements | 21/21 |
  | os12_products | 26/26 |
  | os12_offline | 8/8 |
  | os12_monetization_service | 4/4 |
  | os17_purchases | 18/18 |
  | os12_ui | 4/4 |

  `os12_ui` mağaza yokken artık daha net `IAP_ERR_NO_STORE` metnini de kabul ediyor; testin amacı değişmedi.
- **Tam paket:** bölüm 6'ya bakın.

## 5. Cihazda test edilmesi gerekenler (engeller)

Masaüstünde Google Play yok. Aşağıdakiler yalnız gerçek cihazda ve Play üzerinden doğrulanabilir:

1. **Play'den yüklenmiş bir sürüm gerekiyor.** Telefondaki şu anki derleme debug anahtarıyla imzalı ve yan yüklenmiş. Billing'e bağlanır, ancak Play Console'daki ürünler genelde yalnız Play'den kurulan (dahili test kanalı) ve lisans test hesabı olan kurulumlara döner. Aksi hâlde `NO_PRODUCTS` / `ITEM_UNAVAILABLE` görülür. Artık bu açıkça loglanıyor ve ekranda gösteriliyor.
2. **Yeni sürüm kodu gerekiyor.** `export/reflex-rush.aab` 1.0.7 / kod 8. Bu düzeltmeyi Play'e yüklemek için `version/code` 9'a çıkarılmalı. Bu bir dağıtım kararı olduğu için değiştirmedim.
3. **Play Console:** 8 ürün (`onesecond_*`) "Etkin" olmalı. Test hesabı "Lisans testi"ne eklenmeli.
4. **Gerçek satın alma, bekleyen ödeme, iade ve geri yükleme** uçtan uca cihazda denenmeli. Telefonda satın alma onaylamadım.
5. **iOS:** StoreKit sağlayıcısı yok; iOS'ta mağaza `NO_STORE` olarak kalıyor (önceki davranış).

Cihazda izlemek için:

```bash
adb logcat -s godot:* | grep "\[IAP\]"
```

## 6. Release çıktısı ve tam test sonucu

**Release derlemesi:**

- Komut: `godot --headless --export-release "Android"`. Çıktı scratchpad'e yazıldı; mevcut `export/` dosyalarının üzerine yazılmadı.
- Sonuç: exit 0, 164 MB APK.
- İmza: release anahtarı, SHA-256 `33447be5…`; debug anahtarı değil.
- Manifest:
  - `versionCode=8`, `versionName=1.0.7`
  - `com.android.vending.BILLING` izni
  - `org.godotengine.plugin.v2.OneSecondMonetization` meta-data
- dex: `PlayBillingBridge` sınıfları ve Billing 9 var.
- `android_purchase_provider.gdc` pakette var. Derlenmiş script sıkıştırılmış olduğu için içerik bayt düzeyinde karşılaştırılmadı; export mevcut çalışma ağacından alındı.
- Play'e yüklenecek AAB için önce `version/code` artırılmalı (bkz. 5.2). Ardından:

```bash
godot --headless --path . --export-release "Android" export/reflex-rush.aab
```

Not: preset'te `gradle_build/export_format=0` (APK). AAB almak için bunu 1 yapmak gerekir.

**Tam paket (`./tests/run.sh`):**

- Smoke: **718 PASS / 7 FAIL**. Yedi hatanın hepsi bu işten önce de vardı (oyun sonu `ACTION_RESTART`, Survival "Play Again", OS-09 XP vb.); IAP ile ilgileri yok.
- `run.sh` `set -e` ile smoke adımında durduğu için sonraki paketler o turda çalışmadı. IAP ve satın alma paketleri yukarıda tek tek çalıştırıldı; hepsi geçti.

## 7. Cihaz sonucu (2026-12-06, debug APK, RFCW10JVPQH)

```
[IAP] platform=Android singleton=true provider=android
[IAP] initialize: starting billing connection
[IAP] billing connected; catalog ids=8
[IAP] products loaded: 8 returned, 8 priced, missing=
[IAP] readiness: ... reason=SIGNED_OUT
```

- Billing yaklaşık 0,8 sn'de bağlanıyor ve 8 ürünün 8'i de Google Play'den fiyatlı geliyor. Kök neden düzeltmesi cihazda doğrulandı.
- Kalan tek neden `SIGNED_OUT`: telefondaki yerel veri silinmişti. Giriş yapılınca satın alma açılmalı.
- Gerçek satın alma onaylanmadı.
- Not: readiness satırındaki `products=0` sayacı, fiyat listesi servise işlenmeden hemen önce yazılıyor. Yalnızca log zamanlamasıdır.
