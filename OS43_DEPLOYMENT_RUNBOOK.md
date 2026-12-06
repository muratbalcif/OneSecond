# OS-43A — Dağıtım Runbook'u

> Bu runbook **elle** uygulanır. OS-43A çalışması sırasında hiçbir ortama dağıtım yapılmadı. Hiçbir sezon başlatılmadı, bildirim gönderilmedi ve üretim oyuncu verisi değiştirilmedi.

## ⚠️ Davranış değişiklikleri

1. **Eski bildirim yönetim uçları kaldırıldı.** Firebase `admin` claim'i ile korunan `/api/v1/admin/notifications/*` kaldırıldı. Aynı işlevler artık HMAC + RBAC korumalı `/api/v1/admin/notifications/*` altındadır. `FEATURE_NOTIFICATION_ADMIN` artık hiçbir şeyi açmaz. CLI (`npm run notifications`) aynen çalışır.
2. **Askıya alma uygulanır.** Aktif `PlayerSuspension` kaydı olan oyuncular:
   - Firebase token'ıyla API'ye erişemez (`403 PLAYER_SUSPENDED`).
   - Kullanıcı adıyla giriş yapamaz; kontrol şifre doğrulandıktan sonra yapılır.
   - Bootstrap yapamaz.

   Tablo yeni olduğu için dağıtım anında askıda oyuncu yoktur.
3. **Ödüllü reklam günlük limiti.** Yayınlanmış bir `ads` live config `rewarded_daily_limits` ayarlarsa SSV sayacı daha düşük limiti uygular. Yayın yoksa davranış aynı kalır.

## 0. Ön koşullar

- [ ] `.env` dosyası, `infra/production/.env.example` içindeki OS-43 satırlarıyla güncellendi:

  ```
  FEATURE_ADMIN_API=false
  ADMIN_API_KEYS=
  ADMIN_RATE_LIMIT_PER_MINUTE=300
  ADMIN_LARGE_GRANT_SC=5000
  ADMIN_MAX_GRANT_SC=100000
  ADMIN_TEST_PLAYER_IDS=
  ```
- [ ] **Gizli anahtar üretildi** (sunucuda, asla sohbete veya repoya yazılmadan):

  ```bash
  openssl rand -hex 32
  ```

  `ADMIN_API_KEYS=mzg-prod-2026a:<64 hex>:SUPER_ADMIN|GAME_ADMIN|PLAYER_SUPPORT|MODERATOR|ECONOMY_MANAGER|MARKETING_MANAGER|ANALYTICS_VIEWER`

  - Rolleri gateway'in gerçekten ihtiyaç duyduğu kadarla sınırlayın.
  - Gizli anahtar `PURCHASE_GRANT_SECRET` ile **aynı olamaz**.
  - Aynı gizli anahtar MZG Studio gateway'inin secret store'una konur.
- [ ] Edge proxy: `nginx.conf.example` içindeki `location /api/v1/admin/` bloğu eklendi ve gateway çıkış IP'leri izin listesine alındı.
- [ ] Bakım penceresi belli. Ayrıntı için 1. adımdaki indeks notuna bakın.

## 1. Sunucu dağıtımı (bayrak kapalı)

```bash
cd infra/production && ./deploy.sh --apply
```

`deploy.sh` sırasıyla imajı derler, yedek alır (`backup.sh`), `migrate:deploy` çalıştırır ve API'yi başlatır.

Migration `20261207120000_os43_admin` **yalnız ekleme** yapar:

- **Yeni tablolar:** `AdminAuditLog`, `AdminRequestNonce`, `AdminIdempotencyKey`, `PlayerSuspension`, `AdminNote`, `LiveConfigVersion`, `RankedRatingCorrection`.
- **Yeni kolonlar:**
  - `CompetitiveSeason.rulesConfig`, null olabilir.
  - `PlayerReport.assignedTo`, `resolution`, `resolvedBy`, `resolvedAt`, `evidence` (varsayılan `[]`).
- **İndeksler:** `IF NOT EXISTS` ile oluşturulur.
  - `Player(createdAt)`, `CompetitiveRun(issuedAt)` ve `(status, issuedAt)`, `CurrencyTransaction(createdAt)`.
  - `MatchTicket`, `RewardedAdGrant`, `MonetizationPurchase`, `Duel` üzerinde `(createdAt)`.
  - `OnlineDailyAttempt(utcDate, status)`, `DailyCompetitionCompletion(utcDate)`, `PlayerReport(reviewStatus, createdAt)`.
- **Tetikleyici:** `AdminAuditLog_append_only`. `AdminAuditLog` üzerinde UPDATE ve DELETE yapılamaz.

Kolon silme, yeniden adlandırma veya veri değiştirme yoktur.

**İndeks notu:** Prisma migration'ları transaction içinde çalışır, bu yüzden `CREATE INDEX` `CONCURRENTLY` olmadan yürür ve indekslenen tabloya yazmayı kısa süre kilitler. Büyük tablolarda (`CompetitiveRun`, `CurrencyTransaction`) bunu düşük trafikli bir saatte yapın. Alternatif olarak indeksleri önceden elle `CREATE INDEX CONCURRENTLY IF NOT EXISTS "<aynı ad>" …` ile oluşturabilirsiniz; migration onları atlar.

Kontrol:

```bash
curl -s https://<api>/api/v1/config | jq '.features.FEATURE_ADMIN_API'      # false
curl -s -o /dev/null -w '%{http_code}\n' https://<api>/api/v1/admin/health    # 404 (kapalı)
```

```sql
SELECT count(*) FROM "AdminAuditLog";        -- 0
SELECT tgname FROM pg_trigger WHERE tgname = 'AdminAuditLog_append_only';
```

## 2. Admin API'yi açma

1. `.env` içinde `FEATURE_ADMIN_API=true` yapın ve `ADMIN_API_KEYS` değerini doldurun:

   ```bash
   docker compose up -d --wait api
   ```
2. Gateway'den imzalı `GET /api/v1/admin/me/permissions` isteği atın. Beklenen sonuç: `200` ve rol listesi.
3. Gateway'den imzalı `GET /api/v1/admin/health` isteği atın. Beklenen sonuç: `db` ve `redis` için `ok`.
4. İmzasız istek `401`, gateway dışı IP ise edge'de `403` döner.

Açılış sırasında **hiçbir yazma işlemi otomatik çalışmaz.** Sezon başlatma, kampanya gönderme ve SC hibesi yalnız gateway'den gelen açık, imzalı, gerekçeli isteklerle yapılır.

## 3. Anahtar rotasyonu

1. `ADMIN_API_KEYS="mzg-prod-2026a:<eski>:…,mzg-prod-2026b:<yeni>:…"` ile deploy edin.
2. Gateway'i `mzg-prod-2026b` anahtarına geçirin.
3. `SELECT "keyId", max("createdAt") FROM "AdminAuditLog" GROUP BY 1;` ile eski anahtarın artık kullanılmadığını doğrulayın.
4. Eski girdiyi kaldırıp yeniden deploy edin.

Sızıntı şüphesi varsa ilgili girdiyi hemen kaldırıp deploy edin. Nonce'lar 15 dakika tutulur; eski imzalar ±300 sn penceresi dışında zaten geçersizdir.

## 4. Acil durumlar

| Durum | İşlem |
|---|---|
| Hatalı kampanya veya push fırtınası | `POST /admin/notifications/kill-switch {"active":true,"reason":"…"}` (SA/MM). Push ve bağımlı bayraklar en geç 30 sn içinde kapanır. Geri almak için `active:false`. |
| Hatalı reklam veya mini oyun yayını | `POST /admin/config/{ads|minigames}/rollback {"to_version":N,"reason":"…"}` |
| Bir özelliği acilen kapatma | `flags` alanına taslak oluşturun, önizleyin, sonra yayınlayın (yalnız SA). Deploy'a özel bayraklar buradan kapatılamaz. |
| Admin API'nin tamamını kapatma | `FEATURE_ADMIN_API=false` ile deploy edin veya `ADMIN_API_KEYS` değerini boşaltın (`503`). |
| Gateway anahtarı sızdı | Bkz. §3, girdiyi kaldırıp deploy edin. |

## 5. Geri dönüş

- **Kod:** Önceki imajla yeniden deploy edin. Yeni tablolar ve kolonlar eski kodu etkilemez; eski kod onları okumaz.
- **Şema:** Geri almaya gerek yoktur; değişiklikler ekleme niteliğindedir. Yine de kaldırmak isterseniz tabloları elle `DROP` etmeden önce `backup.sh` yedeği alın. Denetim kayıtları yasal kayıt olabilir.
- **Askıya almalar:** Eski kod `PlayerSuspension` tablosunu okumaz. Geri dönüş sırasında askıdaki oyuncular yeniden giriş yapabilir; bunu bilerek karar verin.

## 6. Bakım

- `AdminMaintenance` 5 dakikada bir 15 dakikadan eski nonce'ları ve 24 saatten eski idempotency kayıtlarını siler.
- `AdminAuditLog` budanmaz (append-only). Saklama politikası gerekirse ayrı bir migration ile bölümleme veya arşivleme planlanmalıdır.
- `LiveConfigVersion` geçmişi silinmez; sürüm başına tek satırdır.
