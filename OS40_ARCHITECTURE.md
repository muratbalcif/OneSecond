# OS-40 — Bildirim Mimarisi

Bu çalışma mevcut OS-22/23/24/25 push altyapısını **genişletir**; ikinci bir bildirim sistemi kurmaz.

| Spec bileşeni | Gerçekleştiği yer | Not |
|---|---|---|
| NotificationModule | `backend/src/notifications/notifications.module.ts` | Mevcut modül genişletildi. |
| NotificationService / Dispatcher | `PushService` (`push.service.ts`) | Mevcut sınıf. Cihazlar, tercihler, worker ve dispatch burada. |
| OutboxService | `outbox.ts` (`enqueuePushOutbox`, `raiseNotification`) + mevcut `PushOutbox` tablosu | Domain işlemiyle aynı transaction içinde yazılır. |
| TemplateService | `catalog.ts` (`CATALOG`, `render`, `deepLink`) | Sürümlü EN/TR şablonlar. |
| PreferenceService | `policy.ts` (`normalizePrefs`, `applyPrefsPatch`) + mevcut `PlayerSettings.values.push` | Tercihler yeni tabloya taşınmadı; eski biçim okunmaya devam eder. |
| DeviceTokenService | `PushService.registerDevice/updateDevice/unregisterDevice` + mevcut `PlayerDevice` | `deviceId` = istemcinin `installationId` değeri. |
| Scheduler / RetentionService | `engagement.service.ts` | Etkinlik, elde tutma, saat dilimine göre zamanlama, uygunluk kontrolü, temizlik. |
| Campaign | `campaign.service.ts`, `NotificationAdminController`, `ops-notifications.ts` CLI | |
| FirebaseMessagingProvider | `fcm.ts` | `FirebaseService` içinde zaten başlatılan firebase-admin uygulamasını kullanır (FCM HTTP v1). Legacy server key yok. |
| AnalyticsService | `NotificationDeliveryEvent` tablosu + admin `metrics` (sunucu); `NotificationService._track` (istemci) | |
| LocalNotificationProvider | Android `LocalReminderReceiver` + `NotificationService._schedule_local_reminders` | Yalnız misafir / push kaydı olmayanlar için. |
| DeepLinkRouter | `services/notifications/deep_link_router.gd` | İzin listesi; bilinmeyen hedef Notification Center'a düşer. |

## Akış

```
Domain olayı (arkadaş isteği, düello, sezon, rank, zamanlayıcı, kampanya)
  └─ aynı DB transaction: SocialNotification (gelen kutusu) + PushOutbox (PENDING, category, engagement, expiresAt)
Worker (NOTIFICATION_WORKER_ENABLED, her N sn; birden çok örnek güvenli)
  ├─ süresi dolan lease'leri geri al, süresi geçen satırları EXPIRED yap
  ├─ PENDING satırları kilitle: UPDATE … WHERE id IN (SELECT … FOR UPDATE SKIP LOCKED)
  ├─ yeniden kontrol: katalog/push, kategori bayrağı, TTL, kampanya durumu, alan uygunluğu (ör. günlük görev bitti mi)
  ├─ oyuncu satırı kilidi (PlayerEngagementState FOR UPDATE) → tercih, sessiz saat, günlük/haftalık bütçe → sentAt rezervi
  ├─ FCM multicast (kanal, TTL, collapse key, APNs başlıkları, rozet)
  └─ sonuç: SENT | DEFER (availableAt) | SKIPPED(neden) | retry (backoff + jitter) | DEAD | BLOCKED (kimlik bilgisi yok)
Cihaz
  ├─ ön planda: OneSecondMessagingService → Godot `message_received` → uygulama içi banner (sistem bildirimi yok)
  ├─ arka planda: FCM SDK, sunucunun seçtiği kanalda gösterir
  └─ dokunma: launch intent extras → `consumeLaunchPayload` / `notification_opened` → DeepLinkRouter
```

PostgreSQL tek doğruluk kaynağıdır. Redis bildirim yolunda kullanılmaz.

## Teslim semantiği

Teslim **en az bir kez** (at-least-once) yapılır. Bir worker FCM'nin kabulünden sonra, `SENT` yazılmadan çökerse lease süresi dolar ve satır tekrar gönderilebilir. `collapseKey = TYPE:dedupeKey` (Android `tag`, APNs `apns-collapse-id`) olduğundan cihazda ikinci kopya ilkinin yerine geçer. Tam olarak bir kez (exactly-once) iddia edilmez.

## Hesap güvenliği

- Bir `installationId` ve bir FCM token'ı aynı anda yalnız **bir** oyuncuya bağlıdır. Hesap değiştiğinde önceki oyuncunun satırındaki token silinir.
- Gönderim cihazları her seferinde `playerId` ile seçilir. Bu yüzden önceki hesabın kuyruktaki mesajları o cihaza ulaşamaz (e2e testi bunu doğrular).
- Çıkışta `DELETE devices/:installationId` token'ı temizler.
- Oyuncu silindiğinde `ON DELETE CASCADE` cihaz, tercih, outbox, gelen kutusu, teslim olayı ve etkileşim durumu satırlarını siler.
- Token'lar hiçbir log'a yazılmaz. İstemci token'ı yalnız bellekte tutar. Payload temizleyici `token|secret|password|authorization|receipt|credential|private` anahtarlarını atar.

## İstemci (Godot)

- `NotificationService` (autoload) sinyalleri: `permission_changed`, `token_updated(registered)`, `notification_received`, `notification_opened`, `unread_count_changed`, `preferences_changed`, `registration_failed`, `registration_completed`.
  - `token_updated` token değerini vermez; yalnız kayıt durumunu bildirir.
- Sağlayıcılar: `AndroidNotificationProvider` (Android eklentisi) ve `NotificationProvider` (devre dışı). Devre dışı sağlayıcı masaüstü, headless ve şimdilik iOS'ta kullanılır.
- Kalıcı durum `user://notifications.cfg` (`meta.version = 1`) dosyasındadır: `installation_id`, izin, açıklama penceresi sayaçları, misafir tercihleri, bekleyen rota, oyun sayacı. Profil kayıt biçimine dokunulmadı.
- Derin bağlantılar `DeepLinkRouter.BLOCKING_SCENES` (gameplay, ranked, matchmaking, tutorial) açıkken bekletilir. Rota `user://` içinde saklanır ve `SceneTree.scene_changed` olayında uygulanır.
