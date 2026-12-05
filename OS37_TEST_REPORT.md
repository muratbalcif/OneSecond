# OS-37 Test Raporu — Akıllı Eşleştirme & Yapay Zekâ Düellosu

Tarih: 2026-12-05. Hiçbir ortama deploy yapılmadı. Bu oturum hiçbir şey commit etmedi.

## 1. Backend (`backend/`)

| Kontrol | Sonuç |
|---|---|
| `npm run lint` | Geçti |
| Birim testleri (`test/*.test.cjs`) | 64/64 geçti (8 yeni: `matchmaking.test.cjs`) |
| `matchmaking.e2e.cjs` (gerçek PostgreSQL + Redis) | Geçti |
| Tüm e2e | 6/8 — `competition.e2e` ve `daily.e2e` "reading 'version'" ile düşüyor; **HEAD üzerinde de aynı şekilde düşüyor** (önceden var olan) |
| Migration sırası / şema kayması | Temiz (yeni tablolar için drift yok) |

Kapsanan davranışlar: deterministik bot motoru (TS ↔ GDScript altın değerleri aynı), beceri penceresi (0–5 sn ±100,
5–15 sn ±400, sonra sınırsız), atomik eşleştirme (aynı oyuncu hem gerçek hem bot maçına düşmez), kullanıcı başına tek
aktif oturum (409 `MATCH_SESSION_ACTIVE`), bayat bilet → `EXPIRED`, iptal / aramaya devam / YZ ile oyna, idempotent
`complete` (`replayed: true`, aynı XP), günlük XP üst sınırı 150, YZ maçlarının RP/sezon/liderlik tablolarını
etkilememesi, `FEATURE_AI_RANKED_MATCHES=true` ile sunucunun açılmaması.

## 2. Godot

| Paket | Sonuç |
|---|---|
| `os37` (`tests/os37_ai_battle.gd`) | 61/61 geçti, hata yok |
| `os30` | Geçti — Arena bölüm sırası beklentisi yeni `MatchGrid` satırını içerecek şekilde güncellendi (`tests/os30_ui.gd`) |
| `os36` | Geçti (ilk koşuda "weekly reset countdown" bir kez düştü, tekrarında geçti; zamanlamaya bağlı kararsız test, OS-37 ile ilgisiz) |
| Diğer paketler (tek tek) | Toplam ≈ 770 başarılı kontrol |

Önceden var olan / OS-37 dışı hatalar (HEAD'de de mevcut):

- `smoke` ana paketi: 7 game-over hatası → `tests/run.sh` `set -e` nedeniyle burada durur.
- `reload`: 3 hata — smoke paketinin aynı dizine yazdığı profile bağlı; smoke düştüğü için beklenen sonuç.
- `os09_daily`: "duplicate callbacks … midnight" — HEAD worktree'de de düşüyor.
- `os17`, `os19`, `os20`, `os21`, `os29_shop_preview`: `--script` ile çalışınca autoload derleme hataları
  (`SceneRouter`, `SaveService` bulunamadı); önceden biliniyor.

## 3. Ekran görüntüleri

`artifacts/os37/` altındaki 11 görüntü (EN/TR YZ Düellosu, Efsanevi seçili, eşleştirme arama/zaman aşımı/bulundu/
çevrimdışı, maç paneli, sonuç ekranı) üretildi ve gözle incelendi; TR metinlerde taşma yok (başlık "YZ DÜELLOSU").

## 4. Çalıştırılmayanlar

- **Fiziksel Android: ÇALIŞTIRILMADI.**
- **Fiziksel iOS: ÇALIŞTIRILMADI.**
- İki gerçek cihazla Hızlı Maç, arka plana alma / yeniden bağlanma, uçak modunda YZ Düellosu — yalnız otomatik
  testlerle (sahte API) doğrulandı. Kontrol listesi: `OS37_DEPLOYMENT_GUIDE.md` §8.
- 1000 eşzamanlı arayan için kapasite testi yapılmadı.
