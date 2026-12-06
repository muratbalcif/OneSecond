# Sonuç Ekranları, Otomatik YZ Eşleşmesi ve Shop Performansı — Uygulama Raporu

Tarih: 2026-12-05 · Production deploy **yapılmadı**, commit **yapılmadı**.

## 1. Shop performansı

### Darboğaz (değişiklikten önce ölçüldü)

`tests/shop_profile.tscn` ile Shop sekmesinin açılışı aşama aşama ölçüldü (masaüstü, pencereli Godot):

| Aşama | Soğuk | Sıcak |
|---|---|---|
| Sahne yükleme (`load`) | 218 ms | 0 ms |
| `_ready` (iskelet + katalog) | 258 ms | ~140 ms |
| İlk kare | 127 ms | ~63 ms |
| **Toplam** | **603 ms** | **~200 ms** |
| Kategori → "Tümü" dönüşü | — | ~180 ms |

- Asıl yük: "Tümü" kategorisinde **120 ürün kartının `_ready` içinde tek seferde kurulması** ve her kategori değişiminde tüm kartların silinip yeniden kurulması.
- İkinci yük: soğuk açılışta sahnenin ve script bağımlılıklarının ana iş parçacığında yüklenmesi (~218 ms).
- Ek bulgu: `MonetizationService`, durum değişmese de `purchase_flow_changed` yayıyor (her çevrimiçi durum güncellemesinde). Shop her seferinde tüm kataloğu yeniden diziyordu.
- Shop ekranı açılırken **ağ isteği ya da IAP başlatması yapmıyor**; cüzdan ve sahiplik yerel servislerden geliyor. Bu yüzden ağ yanıtı beklenen bir nokta yoktu.

### Yapılanlar

- **Kademeli doldurma:** ilk ekran (6 kart) gezinme karesinde kuruluyor, kalanlar `_process` ile karede 12 kart ekleniyor. Yeni bir yenileme eski kuyruğu iptal ediyor; ekran kapanınca devam eden iş kalmıyor.
- **Kart önbelleği:** kartlar `cosmetic_id` ile saklanıyor ve kategori değişiminde yeniden kullanılıyor. Geçersiz kılma anahtarı sahiplik + kuşanılmış durum + dil. Durumu değişen kart (`queue_free` ile, kendi sinyali içindeyken güvenli) yeniden kuruluyor. Ekran kapanınca ağaç dışındaki kartlar serbest bırakılıyor (yetim düğüm yok).
- **Arka planda ön yükleme:** alt menüsü olan bir ekran 0,6 sn sakinleşince Ana Sayfa / Rekabet / Mağaza / Profil sahneleri `ResourceLoader.load_threaded_request` ile işçi iş parçacığında yükleniyor. Gezinme `load_threaded_get` ile hazır sahneyi alıyor.
  - `use_sub_threads=true` bazı GDScript'lerde derleme hatası verdiği için kapalı tutuldu (5 tekrarda hata yok).
- **Gereksiz yeniden çizim:** aynı satın alma akışı durumu tekrar gelirse Shop yeniden çizilmiyor.
- **Önizleme:** ürün kartları zaten önbellekli küçük resim kullanıyordu; ayrıntılı önizleme yalnızca "Önizleme"ye basınca açılıyor (değişmedi).
- **Hata ayıklama ölçümü:** debug derlemelerde `SceneRouter`, logcat'e `SCENE_TIMING <sahne> ready=… first_frame=…` yazıyor (cihazda ölçüm için).

### Sonuç (masaüstü)

| | Önce | Sonra |
|---|---|---|
| Soğuk açılış (ön yüklemesiz) | 603 ms | ~330 ms |
| Soğuk açılış (ön yüklemeli, uygulamadaki gerçek durum) | 603 ms | **~120–140 ms** |
| Sıcak açılış | ~200 ms | **~45 ms** |
| Kategori → "Tümü" | ~180 ms | **~15–20 ms** |

### Telefon (Samsung A53, debug APK)

- Ana Sayfa ↔ Mağaza 6 kez gidip gelindi. Sıcak Shop açılışı: `ready` ≈ 240 ms, ilk kare ≈ 285 ms (ilk parti 8 kartken).
- İlk parti sonra 6 karta indirildi; son ölçüm 7. bölümde.
- Telefonda "önce" ölçümü yok (eski APK'da ölçüm logu yoktu). Önce/sonra karşılaştırması masaüstü profilinden.
- "İlk içerik < 300 ms" hedefi telefonda karşılanıyor. "Gezinme < 100 ms" hedefi telefonda **karşılanmıyor**: sıcak açılışta Ana Sayfa da benzer sürede (~240 ms) açılıyor. Kalan süre sayfa iskeleti ve ilk kartların kurulumu.

## 2. Klasik sonuç ekranı

- **Başlık ve kupa:** "Yeni Rekor!" (altın) / "Oyun Bitti". Mor defneli altın kupa ve neon platform için İstatistik ekranının `stats_trophy_hero` görseli yeniden kullanıldı.
- **Skor kartı:** camgöbeği/mor kenarlık, kupa ikonu, 48 pt skor, pembe başarısızlık nedeni hapı, mod ve süre hapları.
- **Kişisel en iyi şeridi**, üç istatistik kartı (En Yüksek Seviye, En Uzun Seri, Ort. Tepki) ve ödül kartları (XP, görev, başarım).
- **Reklam kartları:** mor "Reklam İzle ve Devam Et" ve altın "Reklam İzle, Skoru İkiye Katla". Mantık değişmedi:
  - `ResultSessionService` uygunluk kontrolü, `_reward_busy` kilidi ve kesinleşmiş oturumda kart gösterilmemesi korunuyor.
  - Yardımlı skor resmi rekordan ayrı tutuluyor (`display_score` / `raw_score` ayrımı aynen).
- **Butonlar:** nane rengi "Tekrar Oyna", yan yana "Mod Değiştir" / "Ana Menü". Alt menüde Ana Sayfa seçili.

## 3. Ranked sonuç ekranı

- **Lig sahnesi:** neon platform, lige göre renklenen defneler (`assets/result/result_laurels.svg`, çalışma anında renklendiriliyor) ve mevcut lig rozeti.
- **Puan bilgisi:** lig adı, önceki değerden sayılan toplam RP, RP değişimi hapı (+ nane / − pembe), terfi/düşme hapı.
- **Lig ilerleme çubuğu:** sunucunun lig tablosundan (`/ranked/me` → `leagues[].min_rp`) ve bu sonucun RP'sinden hesaplanıyor; "X RP ile Gümüş" ve sonraki lig rozeti gösteriliyor. Tablo gelmezse kart gizli kalıyor, uydurma eşik yok.
- **2x2 performans tablosu:** Skor/İsabet, Tepki Süresi, Doğru, Hata · Zaman aşımı — hepsi sunucunun doğruladığı `stats` alanından.
- **Tur tur zaman çizelgesi:** cihazın sunucuya gönderdiği tur sonuçlarından (`round_outcomes`, `ranked_screen.gd` fişe ekliyor).
- **Doğrulama bekleyen / reddedilen sonuç:** RP gösterilmeden durum kartı çıkıyor.
- **Reklam yok:** bu ekranda ödüllü reklam, çarpan ya da yeniden canlanma giriş noktası bulunmuyor (testle doğrulandı).
- **Butonlar:** "Tekrar Oyna", yan yana "Liderlik Tabloları" / "Rekabet". Alt menüde Rekabet seçili.

## 4. Otomatik YZ eşleşmesi

Mevcut OS-37 sistemi incelendi ve yeniden kullanıldı:

- Sunucu önce gerçek rakip arıyor (beceri penceresi zamanla genişliyor).
- `autoBotFallback` olan bilet, süre dolunca serileştirilmiş işlemle bot oturumuna geçiyor; gerçek rakip ya da iptal yarışı kazanırsa ikinci maç açılmıyor.
- Bot zorluğu, `FEATURE_AI_ADAPTIVE_DIFFICULTY` açıkken oyuncunun RP'si, tepki süresi ve son sonuçlarından seçiliyor.
- Bot maçları yalnızca XP veriyor (RP, sezon, PvP istatistiği yok).
- Botlar sabit tohumlu, doğrulanmış mini oyun motorunu kullanıyor.
- "YZ / AI" rozeti rakip kartında, oyun HUD'unda ve sonuçta zaten var.

Değişiklikler:

- **Sunucu:** `MATCHMAKING_BOT_FALLBACK_SECONDS` varsayılanı **15 → 10**. Bilet yanıtına `bot_fallback_seconds` eklendi (geriye uyumlu ek alan).
- **İstemci:**
  - `AiBattleStore` **v2**: otomatik YZ yedeği varsayılan **açık**. v1 dosyaları bir kez açığa çevriliyor; sonra kullanıcının seçimi korunuyor.
  - Arama ekranındaki anahtar aramadan önce görünüyor ve kapatılabiliyor.
  - Açıklama metni artık sunucunun gerçek saniyesini gösteriyor ("%d saniyede…", önceden sabit "15").
- **Bayrak eşlemesi** (yinelenen bayrak eklenmedi):
  - `FEATURE_BOT_MATCHMAKING_FALLBACK` → mevcut `FEATURE_AI_MATCHMAKING_FALLBACK`
  - `BOT_MATCHMAKING_TIMEOUT_SECONDS` → mevcut `MATCHMAKING_BOT_FALLBACK_SECONDS`
  - `FEATURE_BOT_PLAYERS` ve `FEATURE_BOT_DUELS` zaten var.
- **Ad:** "Gogo'ya Karşı Oyna / Play vs Gogo" (Duels kartı). YZ olduğunu belirten "YZ/AI" rozeti açıklama için korunuyor.

## 5. Değişen / eklenen dosyalar

**Godot**

- Shop: `ui/cosmetics/shop_screen.gd`
- Gezinme ve ön yükleme: `services/scene_router.gd`, `ui/safe_screen.gd`
- Klasik sonuç: `ui/menu_screen.gd`, `ui/result/game_result_layout.gd`
- Ranked sonuç: `ui/competition/ranked_result_screen.gd`, `ui/online/ranked_screen.gd`
- Eşleştirme: `ui/competition/matchmaking_screen.gd`, `core/ai_battle/ai_battle_store.gd`
- Yeni görseller: `assets/result/result_laurels.svg`, `assets/result/result_platform.svg` (`tools/generate_result_art.py`)
- Çeviriler: `i18n/en.po`, `i18n/tr.po` (`RR_*` anahtarları, `OS37_AUTO_FALLBACK` biçimi, `DU_PLAY_AI` = Gogo)

**Testler**

- Yeni: `tests/os42_shop_performance.gd`, `tests/os43_results.gd`
- Yeni araçlar: `tests/shop_profile.gd/.tscn`, `tests/result_capture.gd/.tscn`
- Güncellenen: `tests/os33_profile_customize.gd` (kademeli doldurmayı bekliyor), `tests/smoke.gd`, `tests/run.sh`

**Backend**

- `backend/src/config/config.ts`, `backend/src/matchmaking/matchmaking.service.ts`, `backend/test/matchmaking.test.cjs`

**Migration:** veritabanı migration'ı yok. İstemci tarafında `AiBattleStore` v1 → v2 dosya geçişi var.

## 6. Test sonuçları

- `os42` Shop performansı: 8/8.
- `os43` sonuçlar + YZ yedeği: 26/26.
- `os33` Customize: 67/67.
- Backend `npm test`: 64/64.
- Tam `./tests/run.sh`: bkz. 7. bölüm.
- Ekran görüntüleri: `artifacts/results/` (Klasik rekor/sade, Ranked kazanç/terfi/düşme/inceleme; EN+TR).

## 7. Son ölçümler ve tam regresyon

**Telefon son ölçümü yapılamadı.** Debug APK derlendi (`export/reflex-rush.apk`), ama telefondaki uygulama 2026-12-05 20:55'te **farklı imzayla** kurulmuş (muhtemelen başka bir oturumun derlemesi). `adb install -r` `INSTALL_FAILED_UPDATE_INCOMPATIBLE` veriyor. Kaldırıp kurmak telefondaki oturumu ve yerel veriyi sileceği için yapılmadı. Bu yüzden telefondaki geçerli rakam 1. bölümdeki ölçüm (ilk parti 8 kartken).

**Bu işin testleri:**

- os42: 8/8
- os43: 26/26
- os33: 67/67
- os41: 15/15
- os23: 19
- os30: 135
- os37: 61
- os38: 35
- os40: 11
- ui_redesign: 39
- os35: 42
- Backend: 64/64

**Smoke:** 718 PASS / 7 FAIL. Yedisi de bu işten önce de vardı (oyun sonu `ACTION_RESTART` beklentileri vb.).

**`run.sh` tek tek çalıştırma:** `run.sh` smoke'taki eski hatalarda durduğu için süitler tek tek çalıştırıldı. Hata veren süitlerin hiçbiri bu işte değişen dosyaları içermiyor:

- `os29_shop_preview` (`--script` kipi): `ArenaPremiumTheme` → `SettingsService` autoload'u derleme anında bulunamıyor. Dosyalar HEAD'deki haliyle aynı, yani hata bu işten önce de vardı.
- `os09_daily`: 1 FAIL (gece yarısı / yinelenen geri çağrı).
- `os17`, `os19`, `os20`, `os21`: birkaç ERR satırı (çevrimdışı test API'si). Bu süitlerde FAIL yok.

## 8. Deploy komutları (otomatik çalıştırılmadı)

Backend değişikliği küçük ve geriye uyumlu; migration yok. Ops onayıyla:

```bash
cd /opt/reflexrush/infra/production
BACKUP_DIR=/var/backups/reflexrush RETENTION_DAYS=14 ./backup.sh
bash deploy.sh --apply
curl -fsS https://reflexrush-api.mzgstudio.com/api/v1/health/ready
curl -fsS https://reflexrush-api.mzgstudio.com/api/v1/config | head
```

Production `.env` içinde gerekirse:

```
FEATURE_QUICK_MATCH=true
FEATURE_AI_BATTLE=true
FEATURE_AI_MATCHMAKING_FALLBACK=true
MATCHMAKING_BOT_FALLBACK_SECONDS=10
```

`MATCHMAKING_BOT_FALLBACK_SECONDS` zaten `15` olarak yazılıysa, yeni varsayılan devreye girmez; değeri 10 yapmak gerekir.
