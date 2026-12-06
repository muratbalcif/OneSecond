# OS-40 — Firebase Kurulumu

## Mevcut durum (repoda doğrulanan)

| Öğe | Değer |
|---|---|
| Firebase projesi | `balancetech-app` (`google-services.json`) |
| Android paket adı | `com.mzglabs.reflexrush` (`google-services.json`, export preset) |
| iOS bundle id | `com.mzglabs.reflexrush` (`GoogleService-Info.plist`) |
| Sunucu kimliği | Mevcut firebase-admin uygulaması (`FirebaseService`, Auth için zaten kullanılıyor). FCM HTTP v1 aynı servis hesabıyla gönderilir. |

> **Paket adı tutarsızlığı:** OS-40 spec'i Android paketi olarak `com.mzglabs.onesecond` yazıyor. Uygulamanın gerçek paketi `com.mzglabs.reflexrush`; Firebase kaydı da bununla eşleşiyor. `com.mzglabs.onesecond.*` yalnız Kotlin kütüphanesinin namespace'idir. Paket **değiştirilmedi**: değiştirmek Play Store kimliğini, IAP ürünlerini ve Firebase kaydını bozar. Spec yanlışsa düzeltilmeli; gerçekten yeni bir paket isteniyorsa ayrı bir karar gerekir.

## Firebase Console

1. **Project settings → Cloud Messaging:** "Firebase Cloud Messaging API (V1)" etkin olmalı. Legacy API ve server key **kullanılmaz**.
2. **Servis hesabı:** API'nin kullandığı servis hesabının `cloudmessaging.messages.create` izni olmalı. `Firebase Admin SDK Administrator Service Agent` rolü bunu içerir. Anahtar dosyası repoya **girmez**; sunucuda mevcut `FIREBASE_*` ortam değişkenleri / dosya yolu kullanılır.
3. **Android uygulaması** (`com.mzglabs.reflexrush`): SHA-1/SHA-256 parmak izleri zaten Auth için ekli. FCM için ek bir şey gerekmez.
4. **iOS uygulaması:** APNs Authentication Key (.p8) yüklenmeli. Bkz. `OS40_IOS_APNS_SETUP.md`. Bu adım yapılmadı.

## Sunucu kontrolü

- `FirebaseService` başlatılmamışsa (kimlik yok), worker satırları `BLOCKED (FCM_CREDENTIALS_MISSING)` yapar. Satır kaybolmaz; kimlik eklenince yeniden kuyruğa alınabilir.
- Kimlik doğrulaması için gerçek bir gönderim gerekmez: `npm run notifications -- test <campaignId>` yalnız admin'in kendi cihazına gönderir.

## Güvenlik

- FCM token'ları, servis hesabı anahtarı ve `Authorization` başlığı hiçbir log'a yazılmaz.
- İstemci FCM otomatik başlatmayı kapalı tutar (`firebase_messaging_auto_init_enabled=false`). Token yalnız oyuncu bildirime izin verdikten sonra alınır.
- `firebase_analytics_collection_enabled=false`: bildirim analitiği kendi tablomuzda tutulur.
