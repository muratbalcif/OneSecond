# OS-40 — Android Derleme Rehberi

## Bileşenler

| Parça | Yer |
|---|---|
| Godot v2 plugin `OneSecondNotifications` | `plugins/monetization/android/src/main/kotlin/com/mzglabs/onesecond/notifications/` (reklam/IAP ile aynı AAR) |
| AAR çıktısı | `addons/onesecond_ads/bin/onesecond-monetization-release.aar` |
| FCM bağımlılığı | `com.google.firebase:firebase-messaging:25.0.1` (AAR'da `compileOnly`; export'a `addons/mobile_firebase/firebase_export.gd` ekler, firebase-common 22.x ile uyumlu) |
| Godot tarafı | `services/notifications/android_notification_provider.gd` |

## Derleme

```bash
cd plugins/monetization/android && ./build_plugin.sh
```

```bash
godot --headless --path . --export-release "Android" /path/out.apk
```

Release imzası mevcut export preset ve keystore ayarlarıyla yapılır; OS-40 imzaya dokunmaz.

## Manifest (AAR'dan birleşir)

- `android.permission.POST_NOTIFICATIONS` (Android 13+ çalışma zamanı izni).
- `OneSecondMessagingService`: `com.google.firebase.MESSAGING_EVENT`, `exported=false`.
- `LocalReminderReceiver`: `exported=false`.
- `firebase_messaging_auto_init_enabled=false`, `firebase_analytics_collection_enabled=false`.
- Varsayılan kanal: `announcements`.
- **Yok:** full-screen intent, `SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM`, foreground service. Yerel hatırlatmalar inexact `AlarmManager.set` kullanır.
- Tüm `PendingIntent`'ler `FLAG_IMMUTABLE`.

## Kanallar

`social, duels, challenges, rewards, seasons, achievements, reminders, announcements`

- Adlar cihaz diline göre EN/TR'dir.
- `reminders` ve `announcements` `IMPORTANCE_LOW`, diğerleri `DEFAULT`.
- Sunucu `android.notification.channelId` olarak kategoriyi gönderir.

## Doğrulanan (2026-12-06, release APK)

`aapt2 dump xmltree` ve `classes*.dex` incelemesi:

- Paket `com.mzglabs.reflexrush`.
- `POST_NOTIFICATIONS`, plugin meta-data (`org.godotengine.plugin.v2.OneSecondNotifications`), servis + `MESSAGING_EVENT` intent filtresi, receiver ve `firebase_messaging_auto_init_enabled` manifestte.
- dex: `OneSecondNotificationsPlugin`, `OneSecondMessagingService`, `com.google.firebase.messaging.FirebaseMessaging`.

## Doğrulanmayan

**Gerçek cihazda test edilmedi:** izin diyaloğu, token alma, ön plan/arka plan bildirimi, dokunma ile derin bağlantı, yerel hatırlatma ve kanal ayarları. Cihaz test listesi `OS40_TEST_MATRIX.md` içindedir.

## Sorun giderme

| Belirti | Kontrol |
|---|---|
| `Engine.has_singleton("OneSecondNotifications")` false | Export'ta plugin etkin mi; AAR güncel mi (`build_plugin.sh`). |
| Token gelmiyor | Oyuncu izin verdi mi? Auto-init kapalıdır; token yalnız `fetchToken` ile alınır. `google-services.json` paketi eşleşiyor mu? |
| `NoClassDefFoundError: FirebaseMessaging` | `firebase_export.gd` bağımlılık listesinde `firebase-messaging` var mı. |
