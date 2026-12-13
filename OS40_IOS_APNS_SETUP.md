# OS-40 — iOS / APNs Kurulumu

## Durum: kod hazır, cihazda doğrulanmadı

- Köprü: `plugins/monetization/ios/src/one_second_notifications.mm`. `OneSecondAds.xcframework` içinde derlenir ve Android ile aynı `OneSecondNotifications` metot/sinyallerini sunar; `AndroidNotificationProvider` iOS'ta da bunu kullanır.
- Firebase çerçeveleri (Messaging, Crashlytics) `tools/setup_mobile_firebase.sh ios` ile iner, `addons/mobile_firebase` export sırasında ekler.
- Method swizzling kapalıdır; APNs token'ını köprü FCM'e kendisi verir. FCM, oyuncu izin verene kadar token almaz.
- `entitlements/push_notifications="Development"`: App Store dışa aktarımı bunu imzada `production` yapar.

## Yapılması gerekenler

1. Apple Developer → Keys: APNs Auth Key (.p8) oluşturun; Key ID ve Team ID'yi not alın.
2. Firebase Console → Project settings → Cloud Messaging → Apple app configuration: .p8 anahtarını yükleyin.
3. Firebase Console → Crashlytics: iOS uygulaması için etkinleştirin. Her sürümün dSYM dosyalarını (`reflex-rush.xcarchive/dSYMs`) yükleyin; yoksa çökme satırları okunamaz.
4. Gerçek iPhone'da doğrulayın: izin, token kaydı, ön plan banner'ı, arka plan bildirimi, dokununca (soğuk ve sıcak) derin bağlantı, yerel hatırlatma, test çökmesi.
