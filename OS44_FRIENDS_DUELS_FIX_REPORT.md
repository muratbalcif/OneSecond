# OS-44 — Arkadaşlar, Kullanıcı Adı Araması ve Düello Kimliği Düzeltmesi

Tarih: 2026-12-06. Dağıtım yapılmadı. Üretim oyuncu verisine dokunulmadı. Testler yalnız geçici PostgreSQL ve Redis üzerinde koşuldu. Gerçek bildirim gönderilmedi.

## 1. Kök nedenler

| Hata | Kök neden |
|---|---|
| **Kullanıcı adıyla arkadaş bulunamıyor** | `SocialService.search` yalnız `PlayerProfile.displayName` alanında arıyordu. Giriş tutamağı `PlayerCredential.normalizedUsername` hiç sorgulanmıyordu. Kayıt, bootstrap ve misafir yükseltme `displayName` alanını hiç doldurmadığı için bu alan neredeyse herkeste `null`. Sonuç: kullanıcı adı araması pratikte hiç eşleşmiyordu. |
| **Arkadaş kodu güvenilmez** | (a) Arama tam olarak `OS-XXXXXX` biçimini istiyordu. `os abc234`, `OSABC234`, `ABC234` veya paylaşılan mesajın yapıştırılması başarısız oluyordu. (b) İstemcideki "Paylaş" butonu kodun yerine tüm paylaşım cümlesini panoya kopyalıyordu; bu metin aramaya yapıştırıldığında eşleşmiyordu. (c) İstek ve düello hedefi aynı katı biçimi ve bir `PlayerProfile` satırı istiyordu. Profil satırı olmayan eski hesaplar "bulunamadı" alıyordu. (d) Ret bekleme süresi yanlışlıkla reddeden tarafı da engelliyordu. |
| **Düelloda rakip adı `null`** | Düello, hızlı eşleşme ve arkadaş DTO'ları `display_name: profile.displayName ?? null` döndürüyordu ve kullanıcı adını hiç içermiyordu. İstemcide `matchmaking_screen.gd` `str(null)` ile **"<null>"** yazıyordu. Diğer ekranlar herkesi "Oyuncu" olarak gösteriyordu. |

## 2. Çözüm

### Kimlik modeli
- İlişkilerin anahtarı her yerde **iç oyuncu kimliği** (`Player.id`).
- Diğer alanlar ayrı ayrı korunur:
  - `username`: giriş tutamağı.
  - `nickname`: `PlayerProfile.displayName`, isteğe bağlı.
  - `public_code`: arkadaş kodu.
  - `PlayerIdentity.firebaseUid`: kimlik doğrulama.
- Görünen ad için tek kural vardır: takma ad, yoksa kullanıcı adı, yoksa arkadaş kodu. Gerçek bir oyuncu için ad hiçbir zaman boş olmaz.

### Paylaşılan public DTO
`backend/src/social/player-identity.ts` dosyası `PUBLIC_PLAYER_SELECT` ve `presentPlayer()` sağlar. Arkadaş listesi, istekler, arama, profil, düello ve hızlı eşleşme bu DTO'yu kullanır.

```json
{
  "id": "uuid", "player_id": "uuid",
  "public_code": "OS-ABC234", "publicCode": "OS-ABC234",
  "username": "Murat_42",
  "display_name": "Murat_42", "displayName": "Murat_42",
  "nickname": null,
  "avatar_id": "avatar_default", "avatarId": "avatar_default",
  "country": "TR", "level": 7, "league": "silver", "rating_points": 1210,
  "is_bot": false
}
```

- Arkadaş yüzeylerinde ek alanlar gelir: `presence`, `friendship_status` (`NONE | PENDING_OUTGOING | PENDING_INCOMING | FRIENDS`) ve `request_id`.
- **Geriye uyumluluk:**
  - Eski alan adları korunur.
  - `display_name` artık çözümlenmiş adı taşır; eski istemciler "Oyuncu" yerine kullanıcı adını gösterir.
  - Mutasyonlar `publicCode` almaya devam eder.
- E-posta, Firebase UID, şifre veya kurtarma alanı hiçbir zaman dönmez. Bu unit ve e2e testleriyle doğrulanır.
- Gizlilik: `showCountry=false` ise `country` alanı `null` döner; `showPublicStats=false` ise `league` ve `rating_points` `null` döner.

### Arama (`GET /friends/search?q=`)
- Tek alandan hem kullanıcı adı hem arkadaş kodu aranır. Davranış `parseSearchQuery()` ile belirlenir:
  - **Kod:** `OS-ABC234`, `os abc234`, `OSABC234`, `ABC234` ya da içinde kod geçen yapıştırılmış paylaşım metni.
  - **Kullanıcı adı:** Büyük/küçük harfe duyarsız ve **tam** eşleşme. Önek eşleşmesi yapılmaz. Baştaki `@` kabul edilir.
- Şu oyuncular aramada çıkmaz: kişinin kendisi (yanıtta `self: true`), silinmekte olan hesaplar, `publicProfile=false` olanlar ve iki yönde engellenmiş oyuncular.
- Sonuç en fazla 5 kayıttır. Sıralama: önce kod eşleşmesi, sonra kullanıcı adı, sonra takma ad.
- Yanıt `{items, not_found, self, query_kind}` biçimindedir.
- Mevcut Redis hız limiti aynen geçerlidir.

### İstek yaşam döngüsü
- `POST /friends/requests` gövdesinde `player_id`, `public_code`/`publicCode` (normalize edilir) veya `username` kabul edilir.
- Aynı isteğin tekrarı `duplicate: true` ile aynı isteği döndürür. 5 eşzamanlı gönderimde tek satır oluşur.
- Çapraz istek, yani karşı taraf zaten istek göndermişse, otomatik kabul olur.
- Ret bekleme süresi artık yalnız reddedilen göndereni bekletir.
- Bildirim payload'ına `from_public_code` (istek) ve `public_code` (kabul) eklendi.

### Düello ve hızlı eşleşme
- `duels.service` ve `matchmaking.service` aynı DTO'yu kullanır.
- Davet hedefi `player_id` veya normalize edilmiş kod olabilir. Rövanş `player_id` kullanır.
- Davet yanıtı artık `opponent` içerir.
- AI rakip `kind: 'BOT'` ve `is_bot` ile ayrışır; bu dalda değişiklik yok.

### İstemci (Godot)
- `core/online/player_identity.gd` (`PlayerIdentity`): merkezi ad biçimlendirici.
  - `null`, `"<null>"`, `"null"` ve boş değerleri atlar.
  - Sıra: display_name → nickname → username → public_code → yerelleştirilmiş yedek.
  - Kullanan ekranlar: arkadaşlar, düello paneli, düello sonucu, hızlı eşleşme ve sezon listesi.
- **Arkadaş ekranı:**
  - Kod kartında "Kullanıcı adı: @…" satırı var. Kopyala yalnız kodu kopyalar. Paylaş yerel paylaşım sayfasını açar (`ShareService.share_friend_code`); paylaşım yoksa kodu kopyalar.
  - Tek arama alanı: "Kullanıcı adı veya arkadaş kodu". Alan ipucu metni gösterir, Enter ile arar, 120 karaktere kadar yapıştırma kabul eder.
  - Sonuç kartı: avatar, ad, @kullanıcı adı, seviye ve lig, durum.
  - Durum aksiyonları:
    - `NONE` → Arkadaş Ekle
    - `PENDING_OUTGOING` → İptal
    - `PENDING_INCOMING` → Kabul Et
    - `FRIENDS` → Meydan Oku
  - Her durumda Profil butonu da gösterilir.
  - Bir işlemden sonra son arama tekrar çalışır.
  - Gelen ve giden istek satırlarında ad, @kullanıcı adı, seviye ve lig görünür. İşlemler `request_id` kullanır.
  - Profil sekmesinde gelen isteği kabul etme ve `player_id` ile meydan okuma var.
  - Uygulamaya geri dönüldüğünde (`FOCUS_IN`) arkadaşlar, istekler ve arama sekmeleri yenilenir.
  - Hata eşleme: `PLAYER_UNAVAILABLE` ve `INVALID_PLAYER_CODE` → "Oyuncu bulunamadı"; `ALREADY_FRIENDS` ve `DUEL_ALREADY_ACTIVE` için yeni mesajlar.
  - Mevcut yükleniyor, boş, çevrimdışı ve hata durumları korunur.
- **Düello paneli:** Meydan okuma artık `player_id` ile yapılıyor.
- **EN/TR:** 5 yeni anahtar eklendi (`OS44_*`) ve `OS22_SEARCH_PLACEHOLDER` metni güncellendi.

## 3. Değişen dosyalar

**Backend**
- `src/social/player-identity.ts` (yeni): paylaşılan select, DTO, arama ayrıştırıcı ve kod normalizasyonu.
- `src/social/social.service.ts`: arama, hedef çözümleme, istek DTO'ları, ilişki durumu, `request_id`, tekrar ve bekleme düzeltmesi.
- `src/social/duels.service.ts`: paylaşılan DTO, `player_id` ile hedef, davet yanıtında `opponent`.
- `src/matchmaking/matchmaking.service.ts`: gerçek rakip için paylaşılan DTO.
- `src/players/players.service.ts`: bootstrap sırasında eksik profil satırını oluşturur.
- `src/auth/username-auth.service.ts`: misafir kaydında ve misafir yükseltmede `ensureProfile`.
- `prisma/migrations/20261208120000_os44_player_identity/migration.sql` (yeni).
- `test/os44-identity.test.cjs` (yeni), `test/os44-friends-duels.e2e.cjs` (yeni), `test/migration-order.test.cjs`.

**Godot**
- `core/online/player_identity.gd` (yeni).
- `ui/competition/friends_dashboard_screen.gd`, `duels_dashboard_screen.gd`, `duel_result_screen.gd`, `matchmaking_screen.gd`, `season_dashboard_screen.gd`.
- `i18n/en.po`, `i18n/tr.po`.
- `tests/os44_identity.gd` (yeni), `tests/run.sh`.

## 4. Migration ve backfill

`20261208120000_os44_player_identity` **yalnız ekleme** yapar:

```sql
INSERT INTO "PlayerProfile" ("playerId", "updatedAt")
SELECT p."id", CURRENT_TIMESTAMP FROM "Player" p
WHERE NOT EXISTS (SELECT 1 FROM "PlayerProfile" pp WHERE pp."playerId" = p."id")
ON CONFLICT ("playerId") DO NOTHING;
```

- Profil satırı olmayan oyunculara varsayılan profil eklenir: herkese açık, istek ve düello kabul eder.
- Var olan satırlar, arkadaşlıklar, düellolar, cüzdanlar ve satın almalar değişmez. Kimlik, kod veya kullanıcı adı yeniden yazılmaz.
- Tekrar çalıştırılabilir (idempotent).
- Kod tarafında da aynı güvence vardır: bootstrap, misafir kaydı ve misafir yükseltme profili upsert eder.

Dağıtım öncesi etkiyi görmek için:

```sql
SELECT count(*) FROM "Player" p WHERE NOT EXISTS (SELECT 1 FROM "PlayerProfile" pp WHERE pp."playerId" = p."id");
```

Kullanıcı adı ve görünen ad için ayrı bir backfill gerekmez. Ad çalışma anında kullanıcı adından veya koddan çözülür; `displayName` alanını kullanıcı adıyla doldurmak, oyuncunun ileride koyacağı takma adı gölgelerdi.

## 5. Test sonuçları

| Paket | Sonuç |
|---|---|
| Backend unit (`npm test`) | **97/97 ✓**. Yeni `os44-identity.test.cjs` 4/4: kod yazımları, yapıştırılmış metin, ad önceliği, gizlilik, yasak alan yok. |
| **OS-44 e2e** (iki hesap, gerçek HTTP + PostgreSQL) | **8/8 alt test ✓** (aşağıda) |
| Backend e2e (`run-isolated.sh`) | 35 ✓, 4 ✗, 1 atlandı. ✗ olanlar önceden var: `competition.e2e` ve `daily.e2e` (`this.bots.version()` undefined, OS-35'ten kalma). `os40-notifications.e2e` inbox testi aynı `createdAt` kararsızlığı nedeniyle bir kez düştü; tekrar koşumunda OS-40 ve OS-44 birlikte **19/19 ✓**. |
| Godot OS-44 + OS-22 + OS-23 | 32/32, 19/19, 19/19 ✓ |
| Godot geniş regresyon | Bkz. §5.1 |

**OS-44 e2e senaryoları**

Test, Firebase doğrulamasını test içinde taklit eder (`Bearer <provider>.<uid>`). Geri kalan her şey gerçek Nest uygulaması ve PostgreSQL üzerinde çalışır.

1. Profil satırı olmayan eski hesap bootstrap olur. Profil oluşur, kimlik ve kod değişmez. `me/code` kullanıcı adını döndürür.
2. Kullanıcı adı araması: `BÜYÜK`, `@ad` ve tam ad bulunur. Önek eşleşmez. DTO alanları tam; yasak alan yok.
3. Kod araması: 6 farklı yazım ve yapıştırılmış paylaşım metni bulunur. Kendi kodunu arayınca `self`. Kendini ekleme reddedilir.
4. 5 eşzamanlı istekten tek kayıt oluşur. Giden ve gelen listelerde adlar doğru. Arama durumları `PENDING_OUTGOING`/`PENDING_INCOMING` ve `request_id` ile gelir. Kabulden sonra iki tarafın listesinde de adlar doğru ve durum `FRIENDS`. Tekrar istek `ALREADY_FRIENDS` döner.
5. Çapraz istek (kullanıcı adıyla gönderim, küçük harfli kodla karşı istek) otomatik kabul edilir ve arkadaşlık satırı oluşur.
6. Düello:
   - `player_id` ile davet edilir; davet yanıtında rakip adı var.
   - Gelen düelloda ad, kabul, iki taraf için start (gerçek run bileti).
   - Tamamlama ve sonuç adımları doğrulanmış run sonrasındaki servis yoluyla yapılır.
   - Bekleme, sonuç (her iki taraf), geçmiş ve rövanş ekranlarında adlar hiç `null` değil.
7. Misafir yükseltme: oyuncu kimliği ve kodu korunur, kullanıcı adıyla bulunabilir olur.
8. Engelleme: iki yönde de aramada çıkmaz ve istek reddedilir. Engel kaldırılınca bulunur. `publicProfile=false` olan oyuncu bulunmaz.

Koşum:

```bash
cd backend && npm test
cd backend && LC_ALL=en_US.UTF-8 sh test/run-isolated.sh
```

### 5.1 Godot regresyonu

| Paket | Sonuç |
|---|---|
| `os44_identity` (yeni) | 32/32 ✓ |
| `os45_friends_ui` (yeni, OS-45 arkadaş ekranı tasarımı) | 180/180 ✓ |
| `os22_friends`, `os23_duels`, `os24_seasons`, `os27`, `os28_auth`, `os12_*`, `os14/15`, `os16`, `os19`, `os20`, `os20_1`, `os21` | ✓ (os19/20/21'deki `ERROR:` satırları baz çizgide de var) |
| Smoke (`smoke.tscn -- smoke`) | 718 ✓ / 7 ✗. Baz çizgiyle birebir aynı; düşen 7 test oyun sonu ve yeniden başlatma akışında, arkadaş ve düello ekranlarıyla ilgisi yok. |
| `os37` smoke, `os09_daily`, `os11_ui` | ✗. Baz çizgide de düşüyorlardı. |
| `os09_migration`, `os11_migration` | 300 sn sınırında zaman aşımı. Arkadaş ve kimlik koduna dokunmuyorlar; ayrı incelenmeli. |
| `os29_shop_preview` | Koşulmadı; baz çizgide takılıyor. |

## 6. Dağıtım (elle; yapılmadı)

```bash
cd infra/production && ./deploy.sh --apply   # yedek alır, migrate:deploy çalıştırır, API'yi başlatır
```

- Yeni bayrak veya ortam değişkeni yok.
- Migration tek bir `INSERT … WHERE NOT EXISTS`. Kilit etkisi düşük, ama `Player` sayısı büyükse düşük trafikte çalıştırın.

Kontrol:

```sql
SELECT count(*) FROM "Player" p WHERE NOT EXISTS (SELECT 1 FROM "PlayerProfile" pp WHERE pp."playerId" = p."id");  -- 0
```

Geri dönüş: önceki imajı deploy edin. Eklenen profil satırları zararsızdır, eski kod da onları kullanır.

## 7. Android / iOS yeniden derleme

- Sunucu tek başına dağıtılırsa eski istemciler de düzelir: "Oyuncu" ve `<null>` yerine kullanıcı adı görünür, kullanıcı adı ve kod araması çalışır.
- Yeni arama kartları, yerel paylaşım, kullanıcı adı satırı ve `player_id` mutasyonları için **yeni istemci derlemesi gerekir**:
  - **Android:** `export_presets.cfg` içinde sürümü artırın (ör. `version/code=9`, `version/name="1.0.9"`), sonra:

    ```bash
    godot --headless --path . --export-release "Android" export/reflex-rush.apk
    ```

  - **iOS:** Xcode export ve TestFlight. Yerel paylaşım sayfası ve uygulamaya geri dönüşte yenileme ayrıca test edilmeli.
- Sıra: önce sunucu, sonra istemci. Yeni istemci eski sunucuda da çalışır; sonuç kartında `request_id` yoksa Kabul ve İptal butonları gizlenir.

## 8. Gerçek cihaz adımları (iki hesap, iki cihaz)

1. A ve B ile giriş yapın. Arkadaşlar ekranında kendi `@kullanıcı adı` ve kodunuz görünmeli.
2. A, B'nin kullanıcı adını FARKLI büyük/küçük harfle arasın → kart görünür, durum "Arkadaş değil".
3. A, B'nin kodunu `os abc234` biçiminde arasın, sonra B'nin paylaşım mesajını yapıştırıp arasın → ikisi de bulunmalı.
4. B'de "Paylaş" → yerel paylaşım sayfası açılmalı (Android ve iOS ayrı ayrı).
5. A "Arkadaş Ekle" → kart "İstek gönderildi / İptal" olur. B uygulamaya dönünce İstekler'de A'nın adı görünür → Kabul Et.
6. İki tarafta Arkadaşlar listesinde adlar doğru. A "Meydan Oku" → B'nin düellolarında A'nın adı görünür. Düelloyu oynayın: bekleme, sonuç ve geçmiş ekranlarında `<null>` veya "Oyuncu" görünmemeli.
7. Hızlı eşleşme: gerçek rakip adı görünmeli; AI rakipte AI etiketi olmalı.
8. Misafir hesabı kullanıcı adına yükseltin → diğer cihazdan bu kullanıcı adıyla bulunabilmeli, eski arkadaşlıklar korunmalı.
9. B, A'yı engellesin → A, B'yi aramada bulamamalı.
