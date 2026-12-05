# OS-37 Matchmaking API Sözleşmesi

Kapsam: Akıllı Eşleştirme (Hızlı Maç) ve Yapay Zekâ Düellosu sunucu uçları.
Kod: `backend/src/matchmaking/` (`matchmaking.module.ts`, `matchmaking.service.ts`, `ai-bots.ts`).
Tüm yollar `/api/v1` önekiyle sunulur ve `AuthGuard` ister (Firebase ID token veya kullanıcı adı oturumu).

> Dosya adı neden `OS37_*`: spesifikasyon `OS29_*` adlarını istiyordu, ancak repo kökünde `OS29_IMPLEMENTATION_REPORT.md`
> zaten (OS-29 mağaza önizlemesi için) var ve OS-36 de kullanılmış. Çakışmamak için bu çalışma **OS-37** olarak adlandırıldı.

## 1. Özellik bayrakları ve ayarlar

| Ortam değişkeni | Varsayılan | Anlamı |
|---|---|---|
| `FEATURE_QUICK_MATCH` | `false` | Hızlı Maç kuyruğu (`/matchmaking/tickets*`) |
| `FEATURE_AI_BATTLE` | `false` | Sunucu bot oturumları (`/matchmaking/ai-sessions`, bot `start/complete`) |
| `FEATURE_AI_MATCHMAKING_FALLBACK` | `false` | 15 sn sonunda otomatik bot eşleşmesi (oyuncu önceden açtıysa) |
| `FEATURE_AI_ADAPTIVE_DIFFICULTY` | `false` | Bot zorluğu belirtilmezse uyarlamalı seçim (kapalıyken `normal`) |
| `FEATURE_AI_RANKED_MATCHES` | `false` | **Daima false.** `true` verilirse sunucu açılışta hata verir. |
| `MATCHMAKING_TIMEOUT_SECONDS` | `15` (5–120) | "Rakip bulunamadı" teklifinin gösterildiği an |
| `MATCHMAKING_BOT_FALLBACK_SECONDS` | `15` (5–120) | Otomatik bot eşleşmesinin yapıldığı an |
| `AI_BATTLE_ROUND_COUNT` | `10` (yalnız 10) | Tur sayısı; katalog 10 oyunluk olduğu için sabit |

Diğer tüm bayraklar gibi bunlar da `FEATURE_ONLINE_AUTH=true` değilse kapalı sayılır. Gerçek (insan-insan) maç,
mevcut async Düello altyapısını kullandığı için **`FEATURE_DUELS=true` de gerekir**.
`GET /config` yanıtı artık `matchmaking: { timeout_seconds, bot_fallback_seconds, ai_battle_round_count }` alanını içerir.

## 2. Durumlar

**Bilet (`MatchTicket.state`)**: `SEARCHING` → `MATCH_FOUND` | `AI_FALLBACK` | `CANCELLED` | `EXPIRED`.
Bir bilet `SEARCHING` durumundan yalnızca **bir kez**, koşullu güncelleme (`UPDATE … WHERE state='SEARCHING'`) ile çıkar;
bu yüzden aynı bilet için hem gerçek maç hem bot maçı oluşamaz.

**Oturum (`MatchSession.state`)**: `READY` → `IN_PROGRESS` → `COMPLETED` | `CANCELLED` | `EXPIRED`.
Gerçek maçta oturum durumu bağlı düellodan okunur (düello `COMPLETED/FORFEITED` → `COMPLETED`, `EXPIRED/…` → `EXPIRED`).

Spesifikasyondaki `AI_FALLBACK`, `MATCH_FOUND`, `SEARCHING`, `CANCELLED`, `EXPIRED` bilette; `READY`, `IN_PROGRESS`,
`COMPLETED`, `CANCELLED`, `EXPIRED` oturumdadır.

## 3. Eşleştirme kuralları

- Beceri = `RankedRating.ratingPoints` (yoksa 1000).
- 0–5 sn: ±100 RP; 5–15 sn: ±400 RP; 15 sn sonrası (aramaya devam edilirse): sınırsız.
- Aday bilet son **8 sn** içinde yoklanmış olmalı (arka plandaki uygulamalar eşleşmez).
- **20 sn** yoklama gelmezse bilet `EXPIRED` olur (bağlantı kopması). Arama en fazla **180 sn** sürer.
- Engellenmiş oyuncular (iki yönlü) eşleşmez. Kişi kendisiyle eşleşmez.
- Eşleştirme Redis `SET os:mm:pair-lock NX PX 2000` kilidiyle sıraya konur; asıl garanti Postgres
  `Serializable` işlem + koşullu güncellemedir (Redis yoksa yine doğru çalışır).
- Kullanıcı başına tek `SEARCHING` bilet: veritabanında kısmi benzersiz dizin (`MatchTicket_one_searching`).
- Kullanıcı başına tek aktif oturum: oynanmamış bir bot oturumu ya da henüz oynamadığı bir gerçek maç varken yeni arama `409 MATCH_SESSION_ACTIVE`.

## 4. Uç noktalar

Ortak hata zarfı mevcut `ApiError` biçimindedir: `{ "error": { "code", "message", "requestId" } }`.

### `POST /matchmaking/tickets`
Gövde: `{ "idempotency_key": "[A-Za-z0-9_-]{8,64}", "auto_bot_fallback": boolean? }`
- Aynı anahtar → aynı bilet (idempotent). Zaten `SEARCHING` bilet varsa o döner.
- `auto_bot_fallback` yalnız `FEATURE_AI_MATCHMAKING_FALLBACK` açıksa saklanır.
- Yanıt: **Bilet görünümü**
```json
{ "id": "uuid", "state": "SEARCHING", "elapsed_ms": 0, "session_id": null,
  "auto_bot_fallback": false, "fallback_offered": false, "timeout_seconds": 15 }
```
Hatalar: `404 FEATURE_DISABLED`, `400 INVALID_IDEMPOTENCY_KEY`, `409 MATCH_SESSION_ACTIVE`, `429 RATE_LIMITED`.

### `GET /matchmaking/tickets/:id`
Yoklama + kalp atışı (≈1 sn aralık). Önce bayatlık kontrol edilir (20 sn+ sessizlik → `EXPIRED`), sonra
`lastSeenAt` yenilenir ve durum makinesi bir adım ilerletilir (eşleştirme / otomatik bot). Yanıt: bilet görünümü.
`fallback_offered=true` → istemci "Rakip bulunamadı / Yapay zekâya karşı oyna / Aramaya devam et" gösterir.

### `POST /matchmaking/tickets/:id/cancel`
`SEARCHING` ise `CANCELLED`. Eşleşme iptalden önce olduysa yanıt `MATCH_FOUND`/`AI_FALLBACK` döner; istemci maça girer.

### `POST /matchmaking/tickets/:id/keep-searching`
60 sn boyunca teklif gizlenir ve otomatik bot yapılmaz; arama sınırsız beceri aralığıyla sürer.

### `POST /matchmaking/tickets/:id/play-ai`
Gövde (opsiyonel): `{ "difficulty": "easy|normal|hard|expert|legendary" }`. Gerektirir: `FEATURE_AI_BATTLE`.
Bilet hâlâ `SEARCHING` ise `AI_FALLBACK` + bot oturumu; değilse (gerçek maç önce geldi, iptal edildi…) mevcut durum döner.

### `GET /matchmaking/active`
Yeniden bağlanma: `{ "ticket": <bilet görünümü>|null, "session": <oturum görünümü>|null }`.

### `POST /matchmaking/ai-sessions`
Doğrudan Yapay Zekâ Düellosu (çevrimiçi). Gövde: `{ "idempotency_key", "difficulty"? }`. Gerektirir `FEATURE_AI_BATTLE`.
Aynı anahtar aynı oturumu döndürür. Aktif arama varsa `409 MATCH_SEARCH_ACTIVE`.

### `GET /matchmaking/sessions/:id`
**Oturum görünümü**
```json
{ "id": "uuid", "kind": "BOT", "state": "READY", "rounds": 10,
  "seed": "32 hex (yalnız BOT)", "duel_id": null, "expires_at": "ISO",
  "opponent": { "kind": "BOT", "bot_id": "cyber_bot", "display_name": "Cyber Bot",
                "difficulty": "hard", "color": "#C084FC", "is_bot": true },
  "result": null, "affects_ranked": false }
```
Gerçek maçta `opponent = { kind: "PLAYER", id, display_name, avatar_id, is_bot: false }`, `duel_id` dolu, `seed` yok.

### `POST /matchmaking/sessions/:id/start`
- `REAL`: `DuelsService.start` çağrılır → `{ session, run }`; `run` mevcut imzalı yarışma biletidir
  (`RankedTicket.parse` ile aynı biçim). Sonuç mevcut `/competitive-runs/...` gönderimiyle doğrulanır.
- `BOT`: `READY → IN_PROGRESS`, `{ session, run: null }`.

### `POST /matchmaking/sessions/:id/leave`
Yalnız `BOT`: oturum `CANCELLED`; hiçbir istatistik sayılmaz. Gerçek maçta `409 MATCH_SESSION_REAL` (düello hükmen kaybetme kuralları geçerli).

### `POST /matchmaking/sessions/:id/complete`
Yalnız `BOT`. Gövde: `{ "score", "correct", "incorrect", "timeouts", "average_reaction_ms"? }`
(tamsayı; `correct+incorrect+timeouts = 10`, `score = correct`, tepki 0–3000).
Sunucu botun maçını `(seed, difficulty)`'den yeniden üretir, düello eşitlik kurallarıyla karşılaştırır, yalnız
`PlayerAiStats` günceller. **Idempotent:** ikinci çağrı saklı sonucu `replayed: true` ile döndürür, XP tekrar verilmez.
```json
{ "session_id": "uuid", "outcome": "WIN", "xp_awarded": 30, "difficulty": "hard", "bot_id": "cyber_bot",
  "player": { "score": 8, "correct": 8, "incorrect": 2, "timeouts": 0, "average_reaction_ms": 512 },
  "bot": { "score": 7, "correct": 7, "incorrect": 3, "timeouts": 0, "average_reaction_ms": 366 },
  "affects_ranked": false, "replayed": false }
```
XP: Galibiyet 30, Beraberlik 20, Mağlubiyet 10; **günlük üst sınır 150** (UTC günü).

### `GET /matchmaking/ai-stats`
`{ "played", "wins", "losses", "draws", "win_rate", "highest_defeated": "hard"|null }`.

## 5. Bot motoru (sunucu = istemci)

`ai-bots.ts` ve `core/ai_battle/ai_bots.gd` aynı tabloları ve aynı algoritmayı kullanır:
`u = SHA256("{seed}:bot:{difficulty}:{round}:{k}")[0:8] / 2^32`. Tur sırası ranked kataloğuyla aynıdır
(`rankedRoundOrder(seed)`). Doğruluk maç başında bir kez çekilir; her turda tepki (oyun stiline göre dağılım ×
mini oyun hız çarpanı, insan alt sınırı + 20 ms ile tur süresi − 50 ms arasına kırpılır) ve başarı belirlenir.
Bot oyuncunun cevaplarını hiç görmez. İki taraftaki testler aynı "altın" değerleri sabitler.

| Zorluk | Bot | Tepki (ms) | İsabet | Renk | Stil |
|---|---|---|---|---|---|
| easy | Pixel Bot | 650–1200 | %55–70 | #34D399 | steady |
| normal | Nova Bot | 400–850 | %70–82 | #22D3EE | steady |
| hard | Cyber Bot | 280–600 | %82–90 | #C084FC | aggressive |
| expert | Phantom AI | 190–420 | %90–96 | #FCD34D | careful |
| legendary | Omega AI | 130–320 | %95–99 | #F472B6 | aggressive |

## 6. Koruma garantileri

- Bot oturumları `RankedRating`, `RankedRatingEvent`, sezon puanları, `PlayerDuelStats`, `DuelHeadToHead`,
  `CompetitiveScore` / liderlik tablolarına **yazmaz** (e2e testi bunları doğrular).
- Botların `Player` satırı, Firebase hesabı, push cihazı, satın alması yoktur; bu yüzden analitik / aktif kullanıcı /
  push / satın alma hesaplarına girmezler.
- Gerçek Hızlı Maç bir düellodur: PvP galibiyeti, düello SC ödülü ve doğrulama mevcut düello kurallarıyla işler; RP değişmez.

## 7. Veritabanı

Migration: `backend/prisma/migrations/20261205100000_matchmaking_os37/migration.sql`
(`MatchTicket`, `MatchSession`, `PlayerAiStats`; durum/şekil CHECK kısıtları; tek-arama kısmi benzersiz dizini;
tüm FK'ler `Player` silinince CASCADE). Prisma modeli: `backend/prisma/matchmaking.prisma`.
