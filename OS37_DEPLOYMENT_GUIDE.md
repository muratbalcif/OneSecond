# OS-37 Dağıtım Kılavuzu — Akıllı Eşleştirme & Yapay Zekâ Düellosu

> Bu kılavuz yalnızca adımları anlatır. Bu çalışma kapsamında **hiçbir ortama deploy yapılmadı** ve hiçbir şey
> commit edilmedi. Üretim adımları ekip onayıyla, staging doğrulamasından sonra yapılmalıdır.

## 1. Ön koşullar

- Backend: Node ≥ 22, PostgreSQL, Redis (mevcut altyapı). Yeni bağımlılık yok.
- `FEATURE_ONLINE_AUTH=true` ve `COMPETITIVE_TICKET_SIGNING_KEY` (≥ 32 bayt) zaten ayarlı olmalı.
- Gerçek Hızlı Maç düello altyapısını kullandığı için `FEATURE_DUELS=true` gerekir.
- İstemci: bu değişiklikleri içeren yeni Godot derlemesi (Android/iOS). Eski istemciler yeni uçları çağırmaz; sunucu
  geriye uyumludur.

## 2. Veritabanı migration'ı

```bash
cd backend
npm ci
npm run build
npm run migrate:deploy
```

Migration: `20261205100000_matchmaking_os37` — yalnız **yeni** tablolar (`MatchTicket`, `MatchSession`,
`PlayerAiStats`), dizinler ve FK'ler ekler; mevcut tablolarda veri değiştirmez, kilitleme riski düşüktür.
Geri alma gerekirse (özellik kapalıyken):

```sql
DROP TABLE IF EXISTS "PlayerAiStats", "MatchSession", "MatchTicket";
DELETE FROM "_prisma_migrations" WHERE migration_name = '20261205100000_matchmaking_os37';
```

## 3. Ortam değişkenleri

Hepsi varsayılan olarak kapalı / güvenli değerlidir; ilk deploy'da **hiçbirini açmadan** çıkın.

```env
FEATURE_QUICK_MATCH=false
FEATURE_AI_BATTLE=false
FEATURE_AI_MATCHMAKING_FALLBACK=false
FEATURE_AI_ADAPTIVE_DIFFICULTY=false
FEATURE_AI_RANKED_MATCHES=false   # true verilirse sunucu açılmaz (bilinçli koruma)
MATCHMAKING_TIMEOUT_SECONDS=15
MATCHMAKING_BOT_FALLBACK_SECONDS=15
AI_BATTLE_ROUND_COUNT=10          # yalnız 10 kabul edilir
```

## 4. Önerilen açılış sırası

1. **Deploy (bayraklar kapalı).** `GET /api/v1/config` → `features` içinde yeni bayraklar `false`,
   `matchmaking.timeout_seconds = 15` olmalı. Yeni uçlar `404 FEATURE_DISABLED` döner.
2. **Staging'de `FEATURE_AI_BATTLE=true`.** Doğrula: YZ Düellosu açılıyor, `POST /matchmaking/ai-sessions` → `start` →
   `complete` akışı; ikinci `complete` `replayed: true` ve aynı XP; `GET /matchmaking/ai-stats` artıyor;
   `RankedRating` / liderlik tabloları değişmiyor.
3. **`FEATURE_AI_ADAPTIVE_DIFFICULTY=true`** (opsiyonel): zorluk belirtilmeyen oturumlarda uyarlamalı seçim.
4. **Staging'de `FEATURE_QUICK_MATCH=true`** (`FEATURE_DUELS=true` iken). İki test hesabıyla eşleşme, iptal,
   aramaya devam et, 20 sn arka plan sonrası `EXPIRED` ve yeniden bağlanma (`GET /matchmaking/active`) denenmeli.
5. **`FEATURE_AI_MATCHMAKING_FALLBACK=true`**: oyuncu "15 sn'de bulunamazsa YZ ile oyna" anahtarını açtığında 15 sn'de bot.
6. Üretimde aynı sıra; her adımdan sonra metrikleri izleyin (bkz. §6).

İstemci tarafı: release derlemede YZ Düellosu sunucu `FEATURE_AI_BATTLE`'ı bir kez açık bildirmeden görünmez;
sonra çevrimdışıyken son bilinen değer kullanılır. Sunucuda kapatılırsa bir sonraki bağlantıda gizlenir.

## 5. Çok örnekli çalıştırma

- Eşleştirme kilidi Redis'tedir (`os:mm:pair-lock`, 2 sn TTL). Redis geçici olarak yoksa eşleştirme yine doğrudur
  (Postgres `Serializable` + koşullu güncelleme), yalnızca çakışma/yeniden deneme artar.
- Kuyruk durumu Postgres'tedir; API örnekleri durumsuzdur, yatay ölçeklenebilir.
- İstemci saniyede bir yoklar: oyuncu başına ≈ 60 istek/dk, kullanıcı hız sınırının (`RATE_LIMIT_UID_PER_MINUTE`,
  varsayılan 120) altında. 1000 eşzamanlı arayan ≈ 1000 istek/sn toplam yük demektir; bu yük için kapasite testi
  yapılmadı. Büyük ölçekte yoklama aralığını artırmak veya push/websocket eklemek takip işidir.

## 6. İzleme

- `MatchTicket` durum dağılımı (`SEARCHING` birikmesi → eşleştirme sorunu; `EXPIRED` artışı → istemci yoklamayı kesiyor).
- `MatchSession` `kind='BOT'` oranı (gerçek oyuncu havuzu ne kadar küçük).
- `PlayerAiStats.xpToday` dağılımı (150 üst sınırı).
- 409 `MATCH_SESSION_ACTIVE` sayısı (oyuncular yarım kalan maçlara takılıyor mu).

Örnek sorgu:

```sql
SELECT state, count(*) FROM "MatchTicket" WHERE "createdAt" > now() - interval '1 hour' GROUP BY state;
```

## 7. Geri alma

En hızlı yol bayrakları kapatmaktır (`FEATURE_QUICK_MATCH=false`, `FEATURE_AI_BATTLE=false`) ve yeniden başlatmaktır.
Açık arama biletleri 20 sn içinde kendiliğinden `EXPIRED` olur; açık bot oturumları 30 dk içinde sona erer.
Başlamış gerçek maçlar normal düello olarak sürer ve düello kurallarıyla sonuçlanır. Tablolar kalabilir; şema geri
alımı yalnız gerekirse (§2).

## 8. Fiziksel cihaz kontrol listesi (yayın öncesi, henüz ÇALIŞTIRILMADI)

- Android ve iOS: YZ Düellosu uçak modunda başlar, biter, istatistik kaydeder.
- Arama sırasında uygulamayı 30 sn arka plana alıp geri dönme → "Aramanın süresi doldu", Tekrar Ara.
- İki cihazla Hızlı Maç: aynı 10 tur, sonuç düello sonuç ekranında doğrulanmış olarak görünür.
- 360×640 ve büyük telefonlarda TR metinler taşmıyor.
