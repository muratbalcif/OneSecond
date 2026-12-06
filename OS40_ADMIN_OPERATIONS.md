# OS-40 — Yönetim İşlemleri

İki yol vardır:

- HTTP: `/api/v1/admin/notifications/*`. **OS-43A'dan beri** MZG Studio gateway'inin HMAC imzası ve RBAC gerekir (`FEATURE_ADMIN_API`); Firebase `admin` claim'li eski uç kaldırıldı. Bkz. `OS43_ADMIN_API_CONTRACT.md`.
- CLI: `npm run notifications -- <komut>` (API konteynerinde).

CLI kendi içinde worker'ı **çalıştırmaz** (`NOTIFICATION_WORKER_ENABLED=false` zorlanır). Kuyruğa aldığı satırları çalışan API worker'ı gönderir.

```bash
docker compose exec api npm run notifications -- list
```

## Kampanya yaşam döngüsü

`DRAFT → SCHEDULED → ACTIVE → COMPLETED`; `ACTIVE ↔ PAUSED`; her durumdan `CANCELLED`.

| Adım | CLI | Not |
|---|---|---|
| Oluştur | `create --file campaign.json` | Durum `DRAFT` olur. Hiçbir şey gönderilmez. |
| Önizle | `preview <id>` | EN/TR metin, hedef ve **tahmini kitle sayısı**. Kimlik bilgisi göstermez. |
| Test | `test <id> --player <adminPlayerId>` | Yalnız o admin oyuncunun cihazlarına. HTTP'de yalnız çağıran admin'in kendisi. |
| Zamanla | `schedule <id>` | `scheduled_at` yoksa şimdiki zaman yazılır. Gönderim yine de yalnız `ACTIVE` olunca ve `scheduled_at` geldiğinde başlar. |
| Etkinleştir | `activate <id> --confirm "<kampanya adı>"` | Ad birebir eşleşmeli ve `FEATURE_NOTIFICATION_CAMPAIGNS=true` olmalı. **Otomatik etkinleştirme yok.** |
| Duraklat | `pause <id>` | Bekleyen satırlar silinmez, gönderim anında 10 dakika ertelenir (`CAMPAIGN_PAUSED`). `activate` ile devam edince gider. |
| İptal | `cancel <id>` | Bekleyen satırlar `CANCELLED`. Gönderilmiş olanlar geri alınamaz. |
| Ölç | `metrics [--days 7]` | Toplam sayılar: kuyruğa alınan, gönderilen, açılan, atlanan (sebebe göre), ölü. |

`campaign.json` örneği:

```json
{ "name": "kis-sezonu-2026", "title_en": "Reflex Rush", "body_en": "The winter season is here!",
  "title_tr": "Reflex Rush", "body_tr": "Kış sezonu başladı!", "destination": "SEASON_OVERVIEW",
  "audience": { "platforms": ["android"], "locales": ["tr", "en"], "active_within_days": 30 },
  "scheduled_at": "2026-12-20T09:00:00Z" }
```

- Kitle **yalnız** `announcements` tercihini açmış oyunculardan oluşur (varsayılan kapalı).
- Engagement bütçesine, sessiz saatlere ve yerel saate uyar.
- Kitle 500'lük gruplar halinde, oyuncu imleciyle kuyruğa alınır. Worker yeniden başlasa da kaldığı yerden devam eder.
- `destination` 13 hedefli izin listesinden biri olmalı; değilse hata döner.

## Sağlık kontrolleri (SQL, salt okunur)

```sql
-- Durumlara göre kuyruk
SELECT status, count(*) FROM "PushOutbox" GROUP BY 1;
-- Son 24 saatte hata kodları
SELECT "errorCode", count(*) FROM "NotificationDeliveryEvent"
 WHERE "createdAt" > now() - interval '1 day' AND "errorCode" IS NOT NULL GROUP BY 1;
-- Takılı lease (olmamalı)
SELECT count(*) FROM "PushOutbox" WHERE status = 'SENDING' AND "lockedUntil" < now();
```

## Olaylarda yapılacaklar

| Belirti | İşlem |
|---|---|
| `BLOCKED (FCM_CREDENTIALS_MISSING)` artıyor | Firebase kimliğini kontrol edin (`OS40_FIREBASE_SETUP.md`). |
| `QUOTA_EXCEEDED` / `UNAVAILABLE` | Worker otomatik backoff yapar. Gerekirse `NOTIFICATION_BATCH_SIZE` düşürün. |
| Yanlış içerikli kampanya | Hemen `pause`, sonra `cancel`. |
| Tüm push'u durdurmak | `NOTIFICATION_WORKER_ENABLED=false` + API yeniden başlatma. Satırlar `PENDING` kalır, kaybolmaz. |
| Tek kategoriyi durdurmak | İlgili `FEATURE_NOTIFICATION_<KATEGORİ>=false`. Satırlar gönderimde `SKIPPED (FEATURE_DISABLED)` olur. |

`DEAD` satırları otomatik yeniden denenmez. Elle yeniden kuyruğa almak için `status='PENDING', attempts=0` güncellemesi yapılabilir. Önce sebebe bakın.
