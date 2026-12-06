# OS-43A — Test Matrisi

Tarih: 2026-12-06. Testler yalnızca izole ortamlarda koşuldu:

- Geçici `initdb` PostgreSQL 18 ve geçici `redis-server`, ikisi de rastgele port.
- Üretim ve paylaşılan veritabanına dokunulmadı. PostgreSQL sıfırlanmadı, Docker volume silinmedi.
- Gerçek bildirim gönderilmedi; Firebase kimlik bilgisi yoktu.

## Yeni testler

### `backend/test/os43-admin.test.cjs` (unit, 11/11 ✓)

| Test | Doğrulanan |
|---|---|
| ADMIN_API_KEYS ayrıştırma | Çoklu anahtar (rotasyon), bilinmeyen rol, <32 karakter gizli anahtar, tekrarlı kimlik, geçersiz kimlik reddi |
| İmza | Her imzalı alanın (ts, nonce, method, yol, gövde, actor, rol) değişmesi imzayı bozar; yanlış anahtar; yanlış uzunluk istisna atmaz; hex büyük/küçük harf |
| Zaman damgası | ±300 sn sınırları, ondalık ve boş değer reddi |
| RBAC matrisi | SA her izne sahip; AV yalnız `.read`; MM SC veremez; PS büyük hibe yapamaz; MOD PII göremez; GA bayrak yazamaz ve istisnai sezon işlemi yapamaz; denetim kaydı yalnız SA |
| Varsayılan ret | Tüm admin controller yöntemleri bir izin tanımlar (≥70 uç) |
| Mini oyun kimlikleri | `MINIGAME_IDS` ile `data/game_rules.tres` birebir aynı |
| `minigames` doğrulama | Bilinmeyen oyun ve alan, ağırlık, zorluk aralığı, süre listesi, her modda boş katalog |
| `ads` doğrulama | Taban altı ve üstü değerler, güvensiz yerleşim, bilinmeyen ödül tipi |
| `flags` doğrulama | Deploy'a özel bayrak, bilinmeyen bayrak, bağımlılık zinciri, kapalı bağımlılar |
| Denetim redaksiyonu | token, hash ve receipt alanları gizlenir; e-posta maskelenir; bigint dönüştürülür |
| Sezon kuralları | Aralıklar, eksik lig, bilinmeyen alan; özel ödül; varsayılanların değişmediği |

### `backend/test/os43-admin.e2e.cjs` (HTTP + PostgreSQL, 11/11 alt test ✓)

Gerçek Nest uygulaması `createApi()` ile ayağa kaldırılır. İstekler imzalı HTTP ile gönderilir.

| Alt test | Senaryo |
|---|---|
| HMAC | Geçerli imza; imzasız istek; yanlış gizli anahtar; bilinmeyen anahtar; 10 dk eski zaman damgası; gövde değiştirme; **birebir tekrar → `ADMIN_REPLAY`**; anahtarın taşımadığı rol |
| RBAC | AV hibe denemesi → 403 ve `DENIED` denetim kaydı; AV pano okur ama denetim kaydını okuyamaz; GA `flags` taslağı yazamaz |
| Pano | Her metrikte `measured`/`estimated`/`unavailable` etiketi; geçersiz IANA saat dilimi ve >92 günlük aralık → 400 |
| Cüzdan | Aynı Idempotency-Key → aynı yanıt ve `Idempotent-Replay`; aynı anahtarla farklı gövde → 422; anahtarsız → 400; **5 eşzamanlı −30 düzeltme, bakiye 100 → tam 3 başarı, bakiye 10, negatife düşmez**; PS büyük hibe ve düzeltme yapamaz |
| Askıya alma | Geçici askı; PS kalıcı askı veremez; askıdaki hesap doğru şifreyle `PLAYER_SUSPENDED` alır; **yanlış şifrede askı bilgisi sızmaz**; token sürümü artar (oturumlar iptal); askı kaldırılınca giriş engeli kalkar; misafir hesap için `REVOKE_UNSUPPORTED_GUEST` |
| Oyuncu | OS kodu ile arama; detay; wallet, ranked, moderation ve devices bölümleri; bilinmeyen bölüm ve geçersiz UUID → 400 |
| Sezon | Kurallarla taslak; geçersiz kural → 422; düzenleme; planlama; GA erken başlatamaz (istisnai); yanlış onay → 400; SA erken başlatır; ACTIVE sezon düzenlenemez (`SEASON_FROZEN`); ödül önizleme toplamı; erken bitirme, **iki kez bitirme ve yeniden deneme sonrası tek ödül**; başlamış sezon iptal edilemez |
| Ranked | Kabul edilmiş koşuyu geçersiz kılma skoru siler; **ikinci çağrı `duplicate: true`**; ±5000 dışı RP düzeltmesi → 400 |
| Live config | Taban altı reklam taslağı geçersiz, yayın → 422; MM geçerli taslağı yayınlar; ikinci yayın; **rollback yeni sürüm oluşturur ve eski içeriği döndürür**; `GET /config` yayını yansıtır; kill switch push ve kampanyaları kapatıp geri açar; deploy'a özel bayrak taslağı geçersiz |
| Kampanya | MM kampanya oluşturur; test gönderimi QA listesi dışındaki oyuncuya → `NOT_A_TEST_PLAYER` |
| Denetim | Liste okunur ve gizli anahtar içermez; **UPDATE ve DELETE tetikleyici tarafından reddedilir** |

Koşum:

```bash
cd backend && npm run build && LC_ALL=en_US.UTF-8 sh test/run-isolated.sh   # tüm e2e (izole PG + Redis)
node --test test/os43-admin.test.cjs                                        # yalnız unit
```

## Regresyon sonuçları

| Paket | Sonuç | Not |
|---|---|---|
| Backend unit (`npm test`) | **93/93 ✓** (ilk koşuda 90/93) | İlk koşuda 3 `admob-ssv` testi düştü: `MonetizationService` testlerde `LiveConfigService` olmadan kuruluyordu. `@Optional()` ile düzeltildi; 7/7 ✓ |
| Backend e2e (`run-isolated.sh`) | 26/31 ✓, 4 ✗, 1 atlandı | Aşağıya bakın |
| — `competition.e2e`, `daily.e2e` | ✗ (önceden var) | Testler `LeaderboardService` nesnesini `bots` argümanı olmadan kuruyor (`this.bots.version()` → undefined). OS-35 bot entegrasyonundan kalma; OS-43 bu dosyalara dokunmadı. |
| — `os40-notifications.e2e` inbox | ✗ bir kez, sonra 2/2 ✓ | Aynı transaction'da üretilen 23 satır aynı `createdAt` değerini alıyor; UUID sırasına bağlı kararsız test. Tekrar koşumlarında geçti. |
| — `os43-admin.e2e` + `os40-notifications.e2e` | **22/22 ✓ (iki kez)** | |
| Godot `./tests/run.sh` smoke | 718 ✓ / 7 ✗ | Önceki baz çizgiyle birebir aynı (718/7, 104 lambda hatası). `run.sh` ilk hatada durduğu için kalan paketler ayrı koşuldu. |
| Godot kalan paketler (63) | 54 ✓ / 9 ✗ | ✗: `os37`, `reload` (önceki baz çizgide de düşüyordu); `os09_daily`, `os11_ui`, `os17_purchases`, `os19_competition`, `os20_ranked`, `os21_daily` (temiz HEAD worktree'sinde aynı FAIL veya `ERROR:` satırlarıyla tekrarlandı, önceden var); `os29_shop_preview` 3+ saat takıldı ve durduruldu; temiz HEAD worktree'sinde de 120 sn içinde bitmedi (önceden var). |

OS-43'ün Godot tarafındaki değişikliği yalnız iki hata eşleme satırı (`auth_screen.gd`, `settings_screen.gd`) ve 12 `.po` satırıdır. Bunlarla ilgili `os28_auth` paketi ✓.
