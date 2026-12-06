# OS-43A — Uygulama Raporu: Yönetim API'si ve Live Ops

Tarih: 2026-12-06. **Hiçbir ortama dağıtım yapılmadı, commit atılmadı.** Hiçbir sezon başlatılmadı, bildirim gönderilmedi, üretim oyuncu verisi değiştirilmedi.

## Özet

MZG Studio gateway'i için sunucudan sunucuya çalışan bir yönetim API'si eklendi:

- 76 işlem, `/api/v1/admin` altında.
- Kimlik doğrulama HMAC-SHA256 ile; replay koruması PostgreSQL nonce tablosuyla.
- 7 rollü RBAC, her uçta varsayılan ret.
- Değiştirilemeyen (append-only) denetim kaydı.
- Mutasyonlarda zorunlu Idempotency-Key.
- `FEATURE_ADMIN_API` arkasında, varsayılan kapalı.

Live ops üç alanı yönetir: mini oyunlar, reklam politikası ve kill switch bayrakları. Akış taslak → önizleme → yayın → geri alma şeklindedir. Mevcut servisler (sezonlar, ranked, ekonomi defteri, kampanyalar) yeniden kullanıldı; paralel ikinci bir sistem yazılmadı.

Dokümanlar:

- `OS43_ADMIN_API_CONTRACT.md` (imzalama, hatalar, uç listesi, örnekler) ve `OS43_ADMIN_OPENAPI.json`.
- `OS43_ADMIN_PERMISSION_MATRIX.md`, `OS43_LIVEOPS_CONFIGURATION_SCHEMA.md`.
- `OS43_DEPLOYMENT_RUNBOOK.md`, `OS43_TEST_MATRIX.md`.

## Yapılanlar

### Güvenlik (`backend/src/admin/`)

- **`admin-auth.ts`**
  - `RRADMIN1` kanonik metni; ham gövde baytlarının SHA-256'sı.
  - `timingSafeEqual` ile sabit zamanlı karşılaştırma.
  - ±300 sn saat sapması.
  - `ADMIN_API_KEYS` çoklu anahtarı (rotasyon); gizli anahtar ≥32 karakter.
- **`admin.guard.ts`** sırayla şunları kontrol eder:
  1. Bayrak.
  2. Anahtar yapılandırması.
  3. Başlık biçimleri.
  4. Anahtar.
  5. Zaman damgası.
  6. İmza (`req.rawBody` ve `originalUrl` üzerinden).
  7. Rol tavanı.
  8. Nonce. PK ihlali `ADMIN_REPLAY` döner.
  9. Redis hız sınırı.
  10. İzin. Ret denetim kaydına yazılır.

  `AdminMaintenance` süresi dolmuş nonce ve idempotency kayıtlarını budar.
- **`permissions.ts`:** 7 rol ve 34 izin. Servis içi ek kontroller: büyük hibe, düzeltme, PII, kalıcı askı, istisnai sezon işlemleri.
- **`idempotency.interceptor.ts`:** Aynı istek tekrar gelirse kayıtlı yanıtı döndürür. Farklı istek `422`, süren istek `409` alır. Hata durumunda anahtar serbest kalır.
- **`admin-audit.service.ts`:** Aktör, rol, anahtar, istek kimliği, önceki ve sonraki değer, gerekçe ve sonuç yazılır. Gizli alanlar redakte edilir, e-postalar maskelenir. Veritabanı tetikleyicisi UPDATE ve DELETE'i engeller.
- **`main.ts`:** `rawBody: true` eklendi. İmza, JSON ayrıştırılmadan önceki baytlar üzerinden doğrulanır.

### Özellik alanları

| Alan | Uygulama |
|---|---|
| Pano | `admin-dashboard.service.ts`: oyuncu, aktivite (DAU/WAU/MAU, tahmini), oyun, ekonomi, reklam ödülü, bildirim, D1/D7/D30 elde tutma. Her metrik `measured`/`estimated`/`unavailable` etiketlidir. En fazla 92 gün, IANA saat dilimi, `statement_timeout = 8s`. `GET /admin/health`: DB, Redis, outbox, sezon işleri. |
| Oyuncular | Arama (UUID, OS kodu, kullanıcı adı ön eki, e-posta yalnız PII izniyle), detay ve 11 bölüm, askıya alma ve kaldırma, oturum iptali, SC hibe ve düzeltme (defter üzerinden, satır kilidiyle, negatif bakiye yok), kozmetik verme ve geri alma (yalnız `ADMIN_GRANT`), destek mesajı (`SUPPORT_MESSAGE`, EN/TR), notlar, silme talebi incelemesi |
| Askıya alma | `PlayerSuspension` tablosu. Firebase guard'ı, kullanıcı adıyla giriş (şifre doğrulandıktan sonra) ve bootstrap'ta uygulanır. İstemci `PLAYER_SUSPENDED` kodunu `OS43_ERR_ACCOUNT_SUSPENDED` (EN/TR) olarak gösterir. |
| Sezonlar | Taslak, düzenleme (yalnız DRAFT/SCHEDULED), kopyalama, planlama (çakışma kontrolü), başlatma (`confirm` = kod; erken başlatma istisnai), iptal (geçmişi olmayan, başlamamış sezon), bitirme (erken bitirme istisnai), ödül ve finalizasyon yeniden denemesi, arşiv, ödül önizleme. Sezon başına `rulesConfig` (min maç, sıfırlama katsayısı, lig ödülleri) eklendi; boşsa eski davranış geçerlidir. |
| Ranked | Lig ve formül özeti, sezon ve global liderlik tabloları, koşu listesi ve detayı, inceleme (CLEAR/REJECT), geçersiz kılma (skor silinir, RP `RankedRatingCorrection` ile tersine çevrilir, idempotent), RP düzeltmesi (±5000), liderlik tablosu önbelleği yenileme |
| Meydan okumalar / botlar | Günlük meydan okuma geçmişi ve deterministik önizleme. Bot özeti, liste ve detay (salt okunur). Botlar ayrı tabloda tutulur; ödül veya hak alamazlar. |
| Live config | `minigames` / `ads` / `flags`. Doğrulama, fark görüntüleme, advisory lock, rollback = yeni sürüm. `flags` yalnız kapatabilir; bağımlılıkları zorunlu tutar. Bildirim kill switch'i ayrı uçtan yönetilir. |
| Ekonomi / satın alma | Ekonomi yapılandırması (salt okunur, deploy'a özel), işlem defteri, kozmetik katalog güncellemesi (iyimser `catalogVersion`), satın alma listesi, detay ve mutabakat |
| Reklamlar | Ödüllü reklam metrikleri (SSV). Gösterim ve gelir `unavailable` olarak işaretli. |
| Bildirimler | Ayarlar, şablonlar (salt okunur), kampanya listesi, önizleme, oluşturma, test (yalnız `ADMIN_TEST_PLAYER_IDS`) ve durum geçişi (ACTIVE için `confirm` = ad), metrikler. Eski Firebase-claim admin controller'ı kaldırıldı. |
| Moderasyon | Rapor listesi, detay, atama, çözüm, kanıt bağlantıları ve notlar; itiraz kaydı ve kararı (OVERTURNED askıyı kaldırır) |
| Denetim | `GET /admin/audit`: cursor sayfalama ve filtreler (yalnız SA) |

### Şema ve performans

- **Migration:** `20261207120000_os43_admin`, yalnız ekleme yapar. 7 yeni tablo ve 2 tabloda yeni kolonlar var. Toplam 24 indeks var; bunların 11'i pano ve listeleme sorguları için mevcut tablolara eklendi. Ayrıca append-only tetikleyicisi var.
- **Şema kayması:** Prisma diff'inde görülen önceden var olan şema kayması bu migration'a **dahil edilmedi**.
- **Sorgu sınırları:** Tüm listeler sınırlıdır (cursor veya `take ≤ 100`). Raw SQL tarih karşılaştırmaları `AT TIME ZONE 'UTC'` ile yapılır; oturum saat diliminden bağımsızdır.

### İstemci (Godot)

- `ui/auth/auth_screen.gd` ve `ui/settings/settings_screen.gd`: `PLAYER_SUSPENDED` → `OS43_ERR_ACCOUNT_SUSPENDED`.
- `i18n/en.po` ve `i18n/tr.po`: `OS43_ERR_ACCOUNT_SUSPENDED` ve `NOTIF_SUPPORT_MESSAGE` (EN+TR).

### Yapılandırma

`infra/production/.env.example`:

- `FEATURE_ADMIN_API=false`
- `ADMIN_API_KEYS`
- `ADMIN_RATE_LIMIT_PER_MINUTE=300`
- `ADMIN_LARGE_GRANT_SC=5000`
- `ADMIN_MAX_GRANT_SC=100000`
- `ADMIN_TEST_PLAYER_IDS`

`nginx.conf.example` dosyasına gateway IP izin listesi için `location /api/v1/admin/` bloğu eklendi.

## Test sonuçları (özet)

Ayrıntı: `OS43_TEST_MATRIX.md`.

- `os43-admin.test.cjs`: **11/11 ✓**.
- `os43-admin.e2e.cjs`: **11/11 alt test ✓** (HTTP + PostgreSQL + Redis, izole).
- Backend unit tamamı: **93/93 ✓**.
- Backend e2e tamamı: OS-43 ve OS-40 **22/22 ✓**. `competition.e2e` ve `daily.e2e` önceden var olan bir test kurulum hatası nedeniyle düşüyor (`LeaderboardService` bot argümanı eksik).
- Godot: smoke 718/7 baz çizgiyle aynı. Kalan paketlerdeki hatalar temiz HEAD worktree'sinde de tekrarlandı (önceden var).

## Gizli anahtarlar

- `ADMIN_API_KEYS` gizli anahtarları sunucu `.env` dosyasında ve gateway secret store'unda tutulur. Repoda, loglarda ve denetim kayıtlarında yer almaz.
- Testler her koşumda rastgele anahtar üretir.

## Engeller ve bilinen sınırlar

**Engeller (bu iş kapsamında çözülmedi):**

1. **Godot istemcisi `live.minigames` ve `live.ads` değerlerini henüz okumuyor.** Sunucu doğruluyor, yayınlıyor ve `GET /config` ile sunuyor. Ancak oyun içi etki için istemci entegrasyonu gerekir. Tek istisna, sunucuda uygulanan `rewarded_daily_limits`.
2. **MZG Studio gateway entegrasyonu yok.** İmzalama gateway tarafında uygulanmalı; sözleşme ve örnek kod `OS43_ADMIN_API_CONTRACT.md` içinde.
3. **Üretim doğrulaması yok.** Hiçbir gerçek ortamda koşulmadı.

**Bilinen sınırlar (tasarım gereği veya veri yok):**

- Oturum sayısı ve süresi, reklam gösterimi ve geliri sunucuda yok (`unavailable`). DAU/WAU/MAU vekil veriden hesaplanır (`estimated`).
- Misafir hesapların oturumları iptal edilemez (yeniden giriş yolu yok). Bunun yerine askıya alma kullanılır.
- `REVIEW_REQUIRED` koşular onaylansa bile geriye dönük skor ve RP almaz; inceleme yalnız durumu değiştirir.
- Oyuncu seviyesi filtresi yok; seviye yalnız ilerleme anlık görüntüsünde tutuluyor.
- Kozmetik zaman pencereleri uygulanmadı. Bildirim şablonları ve ekonomi ödül miktarları yalnız deploy ile değişir.
- Satın alma yeniden denemesi MZG'nin yeniden göndermesiyle yapılır; sunucu tarafında "yeniden dene" düğmesi yok.
- `AdminAuditLog` budanamaz (tetikleyici). Saklama politikası için ayrı bir plan gerekir.
- Mevcut `SeasonsService` iç denetim yazımı oyuncu olmayan admin kimliğinde sessizce başarısız olur. Bu önceden var olan bir davranıştır. Aynı işlemler `AdminAuditLog` tablosuna doğru yazılır.

## Karar

- **GO (koşullu):** Sunucu, `FEATURE_ADMIN_API=false` ile dağıtılabilir. Migration yalnız ekleme yapar. Bayrak kapalıyken davranış değişikliği yalnız askıya almanın uygulanmasıdır; dağıtım anında askıda oyuncu yoktur.
- **GO (koşullu):** Gateway imzalaması hazır olduğunda ve edge IP izin listesi kurulduğunda `FEATURE_ADMIN_API=true`.
- **NO-GO:** İstemci entegrasyonu gelene kadar mini oyun ve reklam live config'inin oyun içi etkisine güvenilmemeli.
