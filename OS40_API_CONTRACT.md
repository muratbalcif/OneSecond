# OS-40 — API Sözleşmesi

Temel URL: `/api/v1`.

- Tüm uç noktalar Firebase ID token ister (`Authorization: Bearer …`, `AuthGuard`).
- Oyuncu her zaman token'dan belirlenir. İstek gövdesindeki `playerId` kabul edilmez: `forbidNonWhitelisted` olduğundan bilinmeyen alan 400 döner.

Hata biçimi: `{ "code": "…", "message": "…" }`. Kapalı bayrak: `404 FEATURE_DISABLED`.

## Cihazlar

### `POST /notifications/devices/register`

`POST /notifications/devices` aynı işi yapan eski yoldur; eski istemciler için korunur.

```json
{ "installation_id": "uuid", "platform": "android|ios",
  "push_token": "…(opsiyonel)", "app_version": "1.4.0", "build_number": "41",
  "locale": "tr_TR", "timezone": "Europe/Istanbul",
  "permission": "granted|denied|not_determined|provisional|unknown", "enabled": true }
```

- Eski istemciler `device_id` gönderir; `installation_id` ile aynı şeydir.
- Token gönderilmezse kayıt yalnız heartbeat'tir ve saklı token korunur. Tek istisna `permission=denied`; bu durumda token silinir.
- Aynı kurulum başka bir oyuncuya bağlıysa ya da aynı token başka bir satırda duruyorsa, o satırların token'ı silinir.
- Yanıt: `{ "registered": true, "installation_id": "…", "push_enabled": true }`

### `PATCH /notifications/devices/:installationId`

Gövde, register ile aynı alanlardan oluşur; `installation_id` ve `platform` hariç. Kurulum kayıtlı değilse `404 DEVICE_NOT_FOUND` döner.

### `DELETE /notifications/devices/:installationId`

Çıkış işlemidir; token silinir. Yanıt: `{ "unregistered": true }`

## Tercihler

### `GET /notifications/preferences`

Eski alanlar `preferences` altında korunur:

```json
{ "preferences": { "social": true, "duels": true, "daily": true, "seasons": true,
    "quiet_hours_start": 22, "quiet_hours_end": 9, "daily_reminder_hour": 9, "timezone": "UTC" },
  "notification_preferences": { "enabled": true, "social": true, "duels": true, "challenges": true,
    "rewards": true, "seasons": true, "achievements": true, "reminders": true, "announcements": false,
    "quiet_hours_enabled": true, "quiet_hours_start": "22:00", "quiet_hours_end": "09:00",
    "timezone": "Europe/Istanbul", "locale": "tr" } }
```

### `PATCH /notifications/preferences`

`FEATURE_NOTIFICATION_PREFERENCES` gerekir. `notification_preferences` alanlarının herhangi bir alt kümesi gönderilebilir.

| Hata kodu | Sebep |
|---|---|
| `INVALID_TIMEZONE` | Geçerli bir IANA adı değil |
| `INVALID_QUIET_HOURS` | `HH:MM` biçiminde değil |
| `INVALID_PREFERENCE` | Değer boolean değil |

### `PUT /notifications/preferences`

Eski sözleşmedir; korunur. Saat değerleri tamsayıdır (0–23).

## Gelen kutusu

`FEATURE_NOTIFICATION_INBOX` gerekir. Gelen kutusu mevcut `SocialNotification` tablosunu kullanır; `GET social/notifications` aynen çalışmaya devam eder.

### `GET /notifications`

Parametreler:

- `cursor`
- `limit` (1–50, varsayılan 20)
- `category` (`social|duels|challenges|rewards|seasons|achievements|reminders|announcements`)
- `unread=true`
- `locale=en|tr`

```json
{ "items": [ { "id": "uuid", "type": "DUEL_RESULT_READY", "kind": "DUEL_COMPLETED", "category": "duels",
    "title": "Reflex Rush", "body": "Düello sonucun hazır!", "destination": "DUEL_RESULT", "entity_id": "…",
    "payload": {}, "read": false, "opened": false, "created_at": "2026-12-06T10:00:00.000Z", "template_version": 1 } ],
  "next_cursor": "base64url|null" }
```

Sıralama `createdAt desc, id desc` şeklindedir. Cursor bu ikiliyi taşıdığı için sayfalar arasında atlama ya da tekrar olmaz.

### Diğer gelen kutusu uç noktaları

| Uç nokta | İşlev | Yanıt |
|---|---|---|
| `GET /notifications/unread-count` | Okunmamış sayısı | `{ "unread": 3 }` |
| `POST /notifications/:id/read` | Tek bildirimi okundu yapar | Güncel `unread` |
| `POST /notifications/read-all` | Hepsini okundu yapar. Gövde: `{ "category"?: "duels" }` | Güncel `unread` |
| `POST /notifications/:id/opened` | Açıldı ve okundu olarak işaretler | Güncel `unread` |
| `DELETE /notifications/:id` | Yumuşak siler; dedupe anahtarı korunur, olay tekrar oluşmaz | Güncel `unread` |

Başka oyuncunun bildirimi ya da yanlış id için `404 NOTIFICATION_NOT_FOUND` döner.

## Etkinlik

### `POST /notifications/activity`

`FEATURE_PUSH_NOTIFICATIONS` gerekir.

```json
{ "kind": "foreground|game_completed|challenge|ranked|duel", "timezone": "Europe/Istanbul", "locale": "tr" }
```

- Elde tutma döngüsünü sıfırlar ve bekleyen `RETENTION_*` satırlarını `CANCELLED` yapar.
- Token yenileme ya da arka plan yoklaması gibi tür değerleri `400 INVALID_ACTIVITY` döner.
- Sunucu, 10 dakika içindeki tekrarları yazmaz.

## Yönetim (admin)

Gereken koşullar: Firebase `admin` custom claim + `FEATURE_NOTIFICATION_ADMIN`.

| Uç nokta | Açıklama |
|---|---|
> **OS-43A notu:** Bu uçlar artık HMAC + RBAC korumalı `/api/v1/admin/notifications/*` altındadır (Firebase `admin` claim'i kullanılmaz). Test gönderimi yalnız `ADMIN_TEST_PLAYER_IDS` oyuncularına gider; durum geçişleri `reason` ister. Güncel sözleşme: `OS43_ADMIN_API_CONTRACT.md`.

| `GET /admin/notifications/campaigns` | Liste |
| `POST /admin/notifications/campaigns` | `{name, title_en, body_en, title_tr, body_tr, destination?, audience?, scheduled_at?}` |
| `GET /admin/notifications/campaigns/:id/preview` | EN/TR metin + hedef kitle sayısı (kimlik yok) |
| `POST /admin/notifications/campaigns/:id/test` | Yalnız çağıran admin'in kendi cihazlarına |
| `POST /admin/notifications/campaigns/:id/status` | `{status: SCHEDULED\|ACTIVE\|PAUSED\|CANCELLED, confirm?}`. `ACTIVE` için `confirm` = kampanya adının tam hali gerekir. |
| `GET /admin/notifications/metrics?days=7` | `FEATURE_NOTIFICATION_ANALYTICS` gerekir. Toplam sayılar döner. |

`audience` alanının izin verilen anahtarları: `platforms[]`, `locales[]`, `inactive_days_min`, `active_within_days`, `min_app_version`. Başka bir anahtar `400 INVALID_AUDIENCE` döner. SQL kabul edilmez.

## FCM payload

`data` alanı (deep link):

```json
{ "version": "1", "notification_id": "<inbox uuid|''>", "type": "DUEL_RESULT_READY",
  "destination": "DUEL_RESULT", "entity_id": "<duel id|''>", "category": "duels" }
```

- `notification` alanı `{title, body}` taşır ve oyuncunun dilinde render edilir.
- Android ayarları: `channelId = category`, `ttl`, `collapseKey`, `tag`, `priority`.
- APNs başlıkları: `apns-expiration`, `apns-collapse-id`, `apns-priority`, `aps.badge` (okunmamış sayısı), `thread-id`.
