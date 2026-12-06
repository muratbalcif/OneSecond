# OS-40 — Uygulama Raporu

Tarih: 2026-12-06. **Hiçbir ortama dağıtım yapılmadı, commit atılmadı.**

## Özet

Mevcut OS-22…25 push altyapısı tam bir bildirim platformuna genişletildi. İkinci bir sistem kurulmadı.

Akış: domain olayı → politika → kalıcı outbox (PostgreSQL) → worker → FCM HTTP v1 → cihaz → derin bağlantı. Ayrıntı: `OS40_ARCHITECTURE.md`.

## Yapılanlar

### Sunucu (`backend/src/notifications/`)

- **Katalog:** spec'teki 23 tip ve kampanya duyurusu. EN/TR metinler, 8 kategori, 13 hedefli derin bağlantı izin listesi, TTL ve şablon sürümü (`catalog.ts`).
- **Politika:**
  - Ana anahtar ve kategori tercihleri.
  - Oyuncunun saat dilimine göre sessiz saatler (DST uyumlu).
  - Engagement bütçesi: günde 2, haftada 5, en az 6 saat aralık. Oyuncu satırı kilidiyle atomik.
  - (`policy.ts`)
- **Outbox worker:**
  - `SKIP LOCKED` ile kilitleme ve lease.
  - Jitter'lı backoff, `DEAD`, `EXPIRED`.
  - Gönderim anında yeniden kontrol, kampanya duraklatma.
  - Ölü token temizliği.
  - Kimlik yoksa `BLOCKED`.
  - Teslim olayları tablosu.
- **FCM:** `FirebaseMessagingProvider` mevcut firebase-admin uygulamasını kullanır. Kanal, TTL, collapse key ve APNs başlıklarını ayarlar; hata sınıflandırması yapar. Testler için `MockPushProvider` var.
- **Cihazlar:**
  - register / patch / delete uçları.
  - Hesap değiştirmede eski bağın silinmesi.
  - Token rotasyonu.
  - İzin reddedilince token silinir.
- **Gelen kutusu:** liste (cursor), okunmamış sayısı, okundu, tümünü okundu, açıldı, yumuşak silme. Mevcut `SocialNotification` tablosu kullanıldı.
- **Etkileşim:**
  - Etkinlik ucu.
  - 2/5/10/30 gün elde tutma (döngü başına bir kez).
  - Yerel saate göre 09:30 / 18:00 / 20:00 / Pazartesi / Pazar planlama.
  - Düello bitimi −2 saat.
  - Sezon bitimi −24 saat (mevcut servis).
  - Saatlik temizlik.
- **Rank yükselme bildirimi:** `RankedRatingService` içinde.
- **Kampanyalar:**
  - Taslak → zamanla → onaylı etkinleştirme (ad birebir).
  - Duraklat / iptal.
  - Opt-in kitle, 500'lük gruplar.
  - Önizleme, test, metrik.
  - HTTP admin uçları ve `npm run notifications` CLI.
- **Altyapı:**
  - 13 bayrak (hepsi `false`) ve `NOTIFICATION_*` ayarları.
  - Yalnız ekleme yapan migration.

### Android

- Aynı AAR'da ikinci Godot plugin'i (`OneSecondNotifications`).
- 8 kanal (EN/TR).
- `POST_NOTIFICATIONS`.
- Değişmez (`immutable`) PendingIntent'ler.
- Ön planda Godot'ya iletme, arka planda kendi gösterimi.
- Launch payload, yerel hatırlatma (inexact).
- Full-screen intent, exact alarm ve foreground service **yok**.

### Godot

- **`NotificationService` (autoload):**
  - Sağlayıcı seçimi (headless, masaüstü ve iOS'ta devre dışı).
  - `installation_id`, izin akışı (önce açıklama, sistem diyaloğu en fazla bir kez).
  - Kayıt / çıkış, yerel hatırlatmalar.
  - Tercihler (sunucu + misafir).
  - Gelen kutusu API'si, analitik log'u.
- **`DeepLinkRouter`:** izin listesi, sürüm kontrolü, güvenli id. Oyun sırasında rotayı bekletip sonra uygular.
- **UI:**
  - Ana sayfada zil ve okunmamış rozeti.
  - Bildirim Merkezi.
  - İzin açıklama penceresi.
  - Ayarlar → Bildirimler (izin satırı, ana anahtar, 8 kategori, sessiz saatler).
- **i18n:** 65 `NOTIF_*` anahtarı (EN+TR). Spec'teki izin metinleri birebir.

## Testler (gerçek sonuçlar)

Ayrıntı: `OS40_TEST_MATRIX.md`.

- Backend birim **82/82**; e2e (PostgreSQL) **10/10**; migration tekrar deploy OK; Nest DI açılışı OK.
- Yük (mock sağlayıcı, 4 worker): 100 → 315 ms, 1k → 1,5 sn, 10k → 10,6 sn. Tekrar gönderim yok.
- Godot `os49` **18/18**. Diğer suite'ler OS-40 öncesiyle aynı. smoke 718/7, os37'de 3 hata ve reload'da 1 hata temiz HEAD'de de var; OS-40'tan değil.
- Android release APK: manifest ve dex doğrulandı.

### Bulunup düzeltilen gerçek hata

Ham SQL'deki `Date` parametreleri, DB oturum saat dilimi (+03) yüzünden `TIMESTAMP(3)` kolonlarıyla kaymalı karşılaştırılıyordu. Ertelenen satırlar hemen yeniden alınıyor ve sonsuz döngü oluşuyordu. `utc()` yardımcısıyla düzeltildi ve regresyon testi eklendi.

## Bilinen sınırlar ve sapmalar

1. **iOS push yok:** APNs/FCM köprüsü yazılmadı (`OS40_IOS_APNS_SETUP.md`). iOS'ta yalnız gelen kutusu ve ayarlar çalışır.
2. **Android cihazda test edilmedi.** Yalnız derleme ve APK içeriği doğrulandı.
3. **Paket adı:** spec `com.mzglabs.onesecond`, uygulama ve Firebase `com.mzglabs.reflexrush`. Değiştirilmedi.
4. **Davranış değişikliği:** worker artık varsayılan kapalı. Bayraklar açılmadan dağıtılırsa mevcut sosyal/düello/sezon push'ları durur (satırlar kaybolmaz). Bkz. `OS40_DEPLOYMENT_RUNBOOK.md`.
5. `REWARD_CLAIM_AVAILABLE` katalogda var ama sunucuda bekleyen ödül kaydı olmadığı için otomatik tetiklenmiyor.
6. `ACHIEVEMENT_UNLOCKED` ve `PERSONAL_RECORD_BROKEN` yalnız uygulama içinde gösterilir; push gönderilmez.
7. Sosyal izin açıklaması arkadaş/düello paneli açıldığında gösterilir, tam olarak ilk davette değil.
8. Teslim **en az bir kez** yapılır; collapse key cihazda tekrarı birleştirir.
9. Aynı gün bir DST geçişi olursa zamanlanmış slot en fazla 1 saat kayabilir.

## Dokümanlar

`OS40_ARCHITECTURE.md`, `OS40_FIREBASE_SETUP.md`, `OS40_ANDROID_BUILD_GUIDE.md`, `OS40_IOS_APNS_SETUP.md`, `OS40_API_CONTRACT.md`, `OS40_NOTIFICATION_CATALOG.md`, `OS40_RETENTION_POLICY.md`, `OS40_TEST_MATRIX.md`, `OS40_DEPLOYMENT_RUNBOOK.md`, `OS40_ADMIN_OPERATIONS.md`, `OS40_RELEASE_CHECKLIST.md`.

## GO / NO-GO

| Kapsam | Karar | Gerekçe |
|---|---|---|
| Sunucuyu bayraklar kapalı dağıtmak | **GO (koşullu)** | Migration yalnız ekleme yapıyor ve testler geçiyor. Koşul: mevcut push'lar durmasın diye runbook 2a aynı dağıtımda açılmalı ya da duraklama bilinçli kabul edilmeli. |
| Android push'u oyunculara açmak | **NO-GO** | Gerçek cihaz testi yapılmadı (`OS40_TEST_MATRIX.md` 1–12). Testler geçince GO. |
| iOS push | **NO-GO** | APNs köprüsü yok. |
| Kampanyalar | **NO-GO** | Android cihaz doğrulaması ve admin prosedürünün prova edilmesi gerekiyor. |
