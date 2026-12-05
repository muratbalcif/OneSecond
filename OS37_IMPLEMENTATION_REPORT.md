# OS-37 Akıllı Eşleştirme & Yapay Zekâ Düellosu — Uygulama Raporu

**Adlandırma:** Spesifikasyon raporları `OS29_*` olarak istiyordu. Repo kökünde `OS29_IMPLEMENTATION_REPORT.md`
(OS-29 mağaza önizlemesi) zaten var ve en son iş OS-36. Var olan raporu ezmemek için bu çalışma **OS-37** olarak
adlandırıldı: `OS37_IMPLEMENTATION_REPORT.md`, `OS37_MATCHMAKING_API_CONTRACT.md`, `OS37_TEST_REPORT.md`,
`OS37_DEPLOYMENT_GUIDE.md`. Çeviri anahtarları `OS37_*`, ekran görüntüleri `artifacts/os37/`.

Hiçbir şey commit edilmedi, hiçbir ortama deploy edilmedi.

## 1. Özet

| Spesifikasyon | Durum |
|---|---|
| Arena girişleri (Hızlı Maç + Yapay Zekâ Düellosu; Ranked ve Düellolar korunur) | Yapıldı |
| Özellik bayrakları (5 bayrak + 3 ayar, üretimde varsayılan kapalı) | Yapıldı |
| Kuyruk: 0–5 sn yakın beceri, 5–15 sn geniş, 15 sn'de yapay zekâ teklifi / otomatik bot | Yapıldı |
| Atomik + idempotent işlemler, gerçek-vs-bot yarışı, kullanıcı başına tek oturum, Redis kilidi | Yapıldı |
| Durumlar SEARCHING…EXPIRED | Yapıldı (bilet + oturum, bkz. API sözleşmesi §2) |
| Kopma / zaman aşımı / yeniden bağlanma / arka plan | Yapıldı |
| Eşleştirme ekranı (avatar, animasyonlu VS, yer tutucu, süre, iptal, YZ'ye karşı oyna, zaman aşımı paneli, sahte sayı yok) | Yapıldı |
| 5 bot: ayrı karakter çizimi, palet, tepki dağılımı, hata oranı, oyun stili, mini oyun beceri profili | Yapıldı |
| Uyarlamalı zorluk (seviye, ortalama tepki, başarı oranı, son maçlar, ranked RP) | Yapıldı |
| Düello altyapısıyla 10 tur, aynı sıra/seed/süre, doğrulama ve eşitlik kuralları | Yapıldı |
| Gerçek maçlar sunucuda doğrulanır; gerçek zamanlı rakip hareketi taklit edilmez | Yapıldı (async Düello modeli) |
| Savaş üst paneli ve sonuç ekranı | Yapıldı |
| Koruma: RP/sezon/PvP/liderlik yok, ayrı YZ istatistikleri, sınırlı + tekrarsız XP, botlar hesap/analitik dışı | Yapıldı |
| Çevrimdışı YZ Düellosu; Hızlı Maç ağ ister ve YZ'yi önerir | Yapıldı |
| Referans "AI BATTLE" tasarımı | Yapıldı, ekran görüntüleriyle karşılaştırıldı |
| EN + TR | 64 anahtar, ikisi de eksiksiz |
| Testler | Bkz. `OS37_TEST_REPORT.md` |

## 2. Mimari kararlar

1. **Gerçek maç = mevcut async Düello.** Projede gerçek zamanlı PvP yok. İki kişi eşleşince aynı işlemde
   `ACCEPTED` durumlu bir düello açılır (`DuelsService.createMatched`, arkadaşlık gerekmez, engeller geçerli,
   oynama süresi 30 dk). Böylece imzalı bilet, sunucu tekrar oynatma doğrulaması, eşitlik kuralları, hükmen kaybetme,
   SC ödülleri ve PvP istatistikleri **hiç değişmeden** yeniden kullanılır. İstemci rakibin hamlelerini taklit etmez:
   sonuç ekranı mevcut düello sonuç ekranıdır.
2. **Bot maçı = aynı katalog koşucusu.** `RankedTicket.local_ai(seed, difficulty)` ranked/düello ile aynı 10 oyunluk
   sırayı, aynı meydan okumaları ve aynı tur sürelerini üretir; `ranked_screen.gd` bu biletle oynatılır (ranked
   başlatma/gönderme/terk etme çağrıları yapılmaz).
3. **Bot sonucu önceden belirlenir.** `AiBots.simulate(seed, difficulty)` tüm maçı 1. turdan önce hesaplar; ekran
   bot skorunu tur tur açıklar. Sunucu aynı fonksiyonu TypeScript'te çalıştırır; altın değerler iki dilde de test edilir.
4. **Kuyruk Postgres'te, kilit Redis'te.** Bilet durum geçişleri koşullu `UPDATE … WHERE state='SEARCHING'` ile
   `Serializable` işlemde yapılır; tek-arama kısmi benzersiz dizinle zorlanır. Redis yalnızca eşleştirmeyi örnekler arası
   sıraya koyan kısa kilit (`SET NX PX`) olarak kullanılır — kuyruğu Redis'e taşımak, düelloyla aynı işlemde atomik
   oluşturmayı ve kalıcılığı bozacağı için bilinçli olarak yapılmadı.
5. **YZ istatistikleri ayrı.** Sunucuda `PlayerAiStats` tablosu; istemcide versiyonlu ayrı dosya
   `user://ai_battle.json` (`AiBattleStore`, `version: 1`, sürümsüz dosya v1'e taşınır, daha yeni sürüm salt okunur).
   Oyuncu profili (SaveStore / PlayerProgression şeması) **değiştirilmedi**.

## 3. Backend

| Dosya | İçerik |
|---|---|
| `backend/src/common/features.ts` | 5 yeni bayrak |
| `backend/src/config/config.ts` | `MATCHMAKING_TIMEOUT_SECONDS`, `MATCHMAKING_BOT_FALLBACK_SECONDS`, `AI_BATTLE_ROUND_COUNT`; `FEATURE_AI_RANKED_MATCHES=true` açılışı reddeder |
| `backend/src/health/health.module.ts` | `/config` yanıtına `matchmaking` ayarları |
| `backend/src/matchmaking/ai-bots.ts` | Bot tabloları, seed'li simülasyon, profil doğrulama, uyarlamalı zorluk, XP tablosu |
| `backend/src/matchmaking/matchmaking.service.ts` | Bilet / eşleştirme / fallback / oturum / bot sonucu / YZ istatistikleri |
| `backend/src/matchmaking/matchmaking.module.ts` | `MatchmakingController` (13 uç) + modül; `AppModule`'e eklendi |
| `backend/src/social/duels.service.ts` | `createMatched()` eklendi; `compareResults` export edildi (davranış aynı) |
| `backend/prisma/matchmaking.prisma`, `schema.prisma` | `MatchTicket`, `MatchSession`, `PlayerAiStats` + Player ilişkileri |
| `backend/prisma/migrations/20261205100000_matchmaking_os37/` | Migration (CHECK kısıtları, kısmi benzersiz dizin, CASCADE FK) |
| `backend/test/matchmaking.test.cjs`, `matchmaking.e2e.cjs` | Birim + gerçek Postgres e2e testleri |
| `backend/test/migration-order.test.cjs` | Yeni migration sıraya eklendi |

Uç noktalar ve kurallar: `OS37_MATCHMAKING_API_CONTRACT.md`.

## 4. Godot

| Dosya | İçerik |
|---|---|
| `core/ai_battle/ai_bots.gd` (`AiBots`) | Sunucuyla birebir bot motoru, doğrulama, uyarlamalı seçim, düello eşitlik kuralları |
| `core/ai_battle/ai_battle_store.gd` (`AiBattleStore`) | Versiyonlu yerel YZ istatistikleri, savaş kimliğiyle tekilleştirilmiş ve günlük 150 ile sınırlı XP |
| `core/online/ranked_ticket.gd` | `local_ai()`, `is_ai_battle()`; `ai_battle` katalog ve sabit 10 tur kullanır |
| `ui/online/ranked_screen.gd` | YZ modunda üst skor paneli, bot skorunun tur tur açıklanması, sonuç ekranına yönlendirme, terk edince oturum iptali |
| `ui/competition/ai_battle_ui.gd` (`AiBattleUi`) | Palet, bot çizimleri/ikonları, avatar, "YZ" etiketi, skor paneli, oturum açma, bayrak kontrolü |
| `ui/competition/ai_battle_screen.gd` + `scenes/ai_battle.tscn` | Referans "AI BATTLE" zorluk seçimi |
| `ui/competition/matchmaking_screen.gd` + `scenes/matchmaking.tscn` | Hızlı Maç arama ekranı ve tüm durumları |
| `ui/competition/ai_battle_result_screen.gd` + `scenes/ai_battle_result.tscn` | Sonuç ekranı |
| `ui/competition/competition_hub_screen.gd` | Ranked kartının altına Hızlı Maç + YZ Düellosu karoları |
| `services/scene_router.gd` | `ai_battle()`, `matchmaking()`, `ai_match()`, `ai_battle_result()` |
| `ui/safe_screen.gd` | Yeni sahnelerde alt gezinmede Competition etkin |
| `ui/design_system/arena_premium_theme.gd` | `AI_BATTLE_ASSETS` + `assets/ai_battle/` klasörü |
| `assets/ai_battle/*.svg` | 5 özgün bot karakteri (farklı siluetler: kutu-piksel, yuvarlak kulaklıklı, köşeli tepelikli, kukuletalı, boynuzlu taçlı), kahraman robot, 13 ikon, LICENSE |
| `i18n/en.po`, `i18n/tr.po` | 64 `OS37_*` anahtarı |
| `tests/os37_ai_battle.gd`, `tests/os37_capture.gd/.tscn`, `tests/smoke.gd`, `tests/run.sh` | Test paketi ve görüntü yakalama |

`data/game_rules.tres`: yeni mini oyun eklenmedi (mevcut 10 katalog oyunu kullanılıyor), bu yüzden değişiklik yok.

### Bayrakların istemcideki davranışı
- Hızlı Maç: yalnız `FEATURE_QUICK_MATCH` sunucuda açık, oyuncu giriş yapmış ve bağlantı sağlıklıysa. Değilse ekran
  "Hızlı Maç için bağlantı gerekir" der ve YZ Düellosunu önerir.
- YZ Düellosu: sunucuya ulaşılabiliyorsa sunucunun `FEATURE_AI_BATTLE` değeri; ulaşılamıyorsa son bilinen değer
  (`ai_battle.json` içinde önbellek). Debug derlemeleri sunucuya hiç ulaşmamışsa açık kabul eder; **release derlemede
  sunucu bir kez açmadan görünmez.**
- Çevrimiçi + giriş yapmış + bayrak açık: sunucu bot oturumu açılır (seed sunucudan, istatistik ve XP sunucuda).
  Aksi hâlde ya da herhangi bir hata olursa tamamen yerel savaş (cihaz seed'i, yalnız yerel istatistik, ağ çağrısı yok).

## 5. Tasarım karşılaştırması (`artifacts/os37/`)

`ai_battle_en.png` referansla karşılaştırıldı: başlık + robot ikonu, mor kahraman kartı ve sağda robot,
üç bilgi kartı (10 Tur / 1'e 1 Düello / Çevrimdışı Oynanabilir — camgöbeği, mor, pembe çerçeve), "SELECT DIFFICULTY",
beş renkli satır (ikon, renkli zorluk adı, bot adı, bot çizimi, tepki ve isabet aralığı), seçili satırda camgöbeği
çerçeve + parıltı + onay işareti, parlak camgöbeği "Start Battle" ve Competition etkin alt gezinme. Farklar:
satır yüksekliği referanstan biraz kısa (360×640'ta kaydırmasız sığması için), bot çizimleri bizim özgün
karakterlerimiz (referanstaki görseller kopyalanmadı). İlk yakalamalarda (a) TR başlık dar ekranda taşıyordu ve (b) aynı süreçte dil
değiştikten sonra açılan ekranlarda özel başlık metni çizilmiyordu. İkisi de düzeltildi: TR başlık "YZ DÜELLOSU",
başlık artık diğer ekranların kullandığı `CompetitionPremium.header` ile kuruluyor. Fark: robot ikonu referansta
başlığın hemen solunda, bizde geri düğmesinin yanında; başlık ortalı.

Diğer görüntüler: `ai_battle_tr`, `ai_battle_legendary_selected`, `matchmaking_searching`, `matchmaking_timeout(_tr)`,
`matchmaking_offline`, `battle_hud`, `result_victory`, `result_defeat_tr`, `arena_hub`.

## 6. Bilinen sınırlar / takip

- **YZ XP'si ana seviyeye eklenmez.** XP sınırlı ve tekrarsız hesaplanıp YZ istatistiklerinde (`xp_total`, sunucuda
  `xpToday`) tutulur ve sonuç ekranında gösterilir; oyuncu profilinin XP şemasına (PlayerProgression) yeni olay türü
  eklemek profil şeması değişikliği gerektirdiği için yapılmadı. Ana seviyeye katılması ürün kararıdır.
- **Bot maçında oyuncu skoru istemci beyanıdır** (sınırlar ve tutarlılık sunucuda doğrulanır). Yalnız YZ
  istatistiklerini ve günlük 150 ile sınırlı XP'yi etkiler; ranked/PvP'ye hiçbir etkisi yoktur. Gerçek maçlar tam doğrulanır.
- Hızlı Maç'ta "Rövanş" yok: rastgele rakiple rövanş, arkadaşlık isteyen düello daveti kuralına takılır.
  Gerçek maç sonucu mevcut düello sonuç ekranında gösterilir (o ekrana "Yeni Rakip Bul" eklenmedi).
- `OS-36` oturumunun commit edilmemiş değişiklikleri aynı çalışma dizinindeydi (`i18n/*.po`, `tests/smoke.gd`,
  `tests/run.sh`, `ui/design_system/arena_premium_theme.gd`). OS-37 eklemeleri bu dosyalara yalnızca **ekleme** olarak
  yapıldı; commit sırasında iki işin ayrılması gerekir.
- Fiziksel Android / iOS cihaz testleri **ÇALIŞTIRILMADI**.
