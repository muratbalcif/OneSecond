# OS-40 — iOS / APNs Kurulumu

## Durum: ENGELLİ (blocker)

iOS'ta push bildirimi **çalışmıyor ve cihazda doğrulanmadı.**

- Godot iOS tarafında APNs/FCM köprüsü (native plugin) yok. `NotificationService` iOS'ta devre dışı sağlayıcıyı (`NotificationProvider`) kullanır. Token alınmaz, izin istenmez, cihaz kaydı `platform=ios` ile gönderilmez.
- Sunucu tarafı hazır: `FirebaseMessagingProvider` APNs başlıklarını (`apns-expiration`, `apns-collapse-id`, `apns-priority`, `aps.badge`, `thread-id`) zaten ekliyor.
- Uygulama içi gelen kutusu (Notification Center) ve tercihler iOS'ta da çalışır; çünkü yalnız HTTP kullanır.

## Açmak için gerekenler

1. **Apple Developer:**
   - App ID `com.mzglabs.reflexrush` için *Push Notifications* yeteneğini açın.
   - Bir APNs Auth Key (.p8) oluşturun; Key ID ve Team ID'yi not alın.
2. **Firebase Console → Project settings → Cloud Messaging → Apple app configuration:** .p8 anahtarını yükleyin.
3. **Godot iOS plugin (yazılması gereken):**
   - `UNUserNotificationCenter` ile izin, `registerForRemoteNotifications`, FirebaseMessaging `token`.
   - Bildirime dokunma → `userInfo` içinden `version/notification_id/type/destination/entity_id` alanları.
   - Android plugin'iyle aynı sinyal/metot yüzeyi: `permissionStatus`, `requestPermission`, `fetchToken`, `deleteToken`, `consumeLaunchPayload`, `token_received`, `notification_opened` …
   - Bir `IosNotificationProvider` sınıfı yazılmalı ve `NotificationService._ready` içinde seçilmeli.
4. **Export:**
   - `aps-environment` entitlement (development/production).
   - Background Modes → Remote notifications.
   - `GoogleService-Info.plist` içinde `IS_GCM_ENABLED=true`.
5. **Doğrulama:** gerçek bir iPhone'da izin, token kaydı, ön plan banner'ı, arka plan bildirimi ve dokununca derin bağlantı test edilmeli.

## Bu sürümde iddia edilmeyenler

- iOS'ta push teslimi.
- iOS yerel hatırlatmaları.
- Rozet (badge) sayısının cihazda doğru göründüğü.
