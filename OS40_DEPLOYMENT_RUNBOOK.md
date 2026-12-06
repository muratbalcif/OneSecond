# OS-40 — Dağıtım Runbook'u

> Bu runbook **elle** uygulanır. OS-40 çalışması sırasında hiçbir ortama dağıtım yapılmadı.

## ⚠️ Davranış değişikliği: mevcut push'lar duraklar

OS-40 öncesinde push worker'ı `FEATURE_ONLINE_AUTH=true` olduğu her ortamda otomatik başlıyordu. Artık:

- Worker yalnız `NOTIFICATION_WORKER_ENABLED=true` ise başlar.
- Her satır gönderilmeden önce `FEATURE_PUSH_NOTIFICATIONS` ve kategorinin bayrağına bakılır.

Bu yüzden yeni sürüm yalnız dağıtılırsa (bayraklar `.env`'e eklenmeden) **mevcut arkadaş/düello/sezon push'ları gönderilmez**. Satırlar `PENDING` kalır, kaybolmaz, gelen kutusu yazılmaya devam eder. Eski davranışı korumak için 2. adımdaki ilk grubu aynı dağıtımda açın.

## 0. Ön koşullar

- [ ] `OS40_FIREBASE_SETUP.md`: FCM HTTP v1 açık; servis hesabının gönderme izni var.
- [ ] `infra/production/.env`, `.env.example`'daki OS-40 satırlarıyla güncellendi; hepsi `false`.
- [ ] Bakım penceresi ve geri dönüş sorumlusu belli.

## 1. Sunucu dağıtımı (bayraklar kapalı)

```bash
cd infra/production && ./deploy.sh --apply
```

`deploy.sh` sırasıyla şunları yapar:

1. İmajı derler.
2. `backup.sh` ile migration öncesi yedek alır.
3. `migrate:deploy` çalıştırır.
4. API'yi başlatır.

Migration `20261206120000_os40_notifications` **yalnız ekleme** yapar (`ADD COLUMN IF NOT EXISTS`, `CREATE TABLE IF NOT EXISTS`, indeksler). Ayrıca mevcut `DUEL_%` / `SEASON_%` gelen kutusu satırlarına kategori yazar. Kolon silme, yeniden adlandırma ya da veri silme yoktur.

Kontrol:

- `GET /api/v1/health` → `features` içinde OS-40 bayrakları `false`.
- `SELECT status, count(*) FROM "PushOutbox" GROUP BY 1;` → yeni `SENT` satırı oluşmuyor (worker kapalı).

## 2. Kademeli açma

Her adımdan sonra 24 saat izleyin (`OS40_ADMIN_OPERATIONS.md` → sağlık kontrolleri).

| Adım | Bayraklar | Etki |
|---|---|---|
| a | `NOTIFICATION_WORKER_ENABLED=true`, `FEATURE_PUSH_NOTIFICATIONS=true`, `FEATURE_NOTIFICATION_SOCIAL=true`, `FEATURE_NOTIFICATION_DUELS=true`, `FEATURE_NOTIFICATION_SEASONS=true` | Eski işlemsel push'ları geri getirir. |
| b | `FEATURE_NOTIFICATION_INBOX=true`, `FEATURE_NOTIFICATION_PREFERENCES=true` | Gelen kutusu, ayar ekranı. Önce yeni istemci yayımlanmalı. |
| c | `FEATURE_NOTIFICATION_LOCAL_REMINDERS=true` | Misafirler için yerel hatırlatma. |
| d | `FEATURE_NOTIFICATION_CHALLENGES=true`, `FEATURE_NOTIFICATION_REWARDS=true` | Saat dilimine göre günlük/haftalık hatırlatmalar. |
| e | `FEATURE_NOTIFICATION_RETENTION=true` | 2/5/10/30 gün geri çağırma. |
| f | `FEATURE_ADMIN_API=true` (OS-43A, HMAC anahtarlarıyla), `FEATURE_NOTIFICATION_ANALYTICS=true` | Yönetim uçları ve metrikler. `FEATURE_NOTIFICATION_ADMIN` artık kullanılmıyor. |
| g | `FEATURE_NOTIFICATION_CAMPAIGNS=true` | Kampanyalar mümkün olur. Yine de her kampanya ayrıca `activate --confirm` ister. |

Bayrak değiştirmek için `.env` düzenlenir, ardından:

```bash
docker compose up -d --wait api
```

Birden fazla API örneği güvenlidir: outbox `FOR UPDATE SKIP LOCKED` ve lease kullanır.

## 3. İstemci yayımı

- Android: yeni AAR ile release build (`OS40_ANDROID_BUILD_GUIDE.md`), önce iç test kanalı.
- Eski istemciler etkilenmez:
  - `POST /notifications/devices` ve `PUT /notifications/preferences` korunur.
  - `GET social/notifications` aynen çalışır.
- iOS: push yok (`OS40_IOS_APNS_SETUP.md`). Gelen kutusu ve ayarlar çalışır.

## Geri dönüş

| Seviye | İşlem |
|---|---|
| Hızlı | `NOTIFICATION_WORKER_ENABLED=false` → gönderim durur, veri kalır. |
| Kategori | İlgili `FEATURE_NOTIFICATION_*=false`. |
| Kod | Önceki imaja dönün. Yeni kolonlar ve tablolar eski kodla uyumludur (eski kod onları okumaz). Migration'ı geri almaya **gerek yok**. |
| Veri | Gerekirse `restore.sh` ile migration öncesi yedek. Son çare; sonraki tüm yazmaları kaybettirir. |

**Yapılmayacaklar:** PostgreSQL sıfırlama, Docker volume silme, diğer VPS servislerine dokunma.
