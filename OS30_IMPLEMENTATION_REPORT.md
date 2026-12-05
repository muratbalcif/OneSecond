# OS-30 — Arena ve Oyuncu İlerlemesi Premium UI Yeniden Tasarımı

Durum: istemci tarafı tamamlandı. Arena (Rekabet merkezi) ve Oyuncu İlerlemesi ekranları referans görsellere göre yeniden kuruldu, gerçek uygulamada (masaüstü + Galaxy A53) render alınıp referansla yan yana karşılaştırıldı. Yeni `os30` testi 135/135 geçiyor; `./tests/run.sh` yalnızca HEAD'de de var olan, OS-30 ile ilgisiz hatalar yüzünden tamamen yeşil değil (bkz. §11). Backend sözleşmeleri, servisler, kayıt formatı ve global viewport ayarı değiştirilmedi. Üretime dağıtım yapılmadı, commit atılmadı.

## 1. Ekran analizi

| Konu | Kaynak |
|---|---|
| Arena sahnesi / denetleyici | `scenes/competition.tscn`, `ui/competition/competition_hub_screen.gd` |
| Arena parçaları | `arena_header.gd`, `arena_status_indicator.gd`, `season_hero_card.gd`, `ranked_play_card.gd`, `competition_module_tile.gd` |
| İlerleme sahnesi / denetleyici | `scenes/progression.tscn`, `ui/progression/progression_screen.gd` (`page == &"dashboard"`) |
| Ortak kabuk, güvenli alan, alt menü | `ui/safe_screen.gd`, `ui/components/arcade_bottom_navigation.gd` |
| Bağlantı / oturum / özellik bayrakları | `OnlineService.state`, `.player`, `.enabled(...)`, `.configured()` |
| Sezon verisi | `/seasons/current`, `/seasons/{id}/me` (değişmedi) |
| XP / seviye | `PlayerProgression.level_progress()` — seviye içi `earned/required` |
| Görev, haftalık, başarım, ödül | `daily_missions()`, `weekly_objectives()`, `achievements()`, `data["reward_ledger"]` |
| Kuşanılmış avatar / çerçeve | `CosmeticService.loadout.avatar_id / frame_id` |
| Yönlendirme | `SceneRouter.*` (değişmedi) |

Önceki durumun sorunları: Arena oturum kapalıyken "Offline" gösteriyordu; ayrı büyük "Giriş yap" bandı vardı; sezon kartı boş bir mor blok halindeydi; 2×2 ızgarada ikonlar başlığın üstündeydi; arka plan düz renkti; alt menü ve İlerleme ekranında Profil sekmesi aktif görünmüyordu.

## 2. Referans analizi (462×798 görsel, 390 mantıksal birim genişlik)

Ölçek: 1 mantıksal birim = 1080/390 ≈ 2.77 piksel (proje 1080 genişliğinde `canvas_items` + `expand` ile çiziliyor; global viewport ayarına dokunulmadı).

| Öğe | Referans (mantıksal) | Uygulanan |
|---|---|---|
| Yatay kenar boşluğu | ~10 | 12 (7 dış + 5 parıltı payı) |
| Sezon kartı | 150 yükseklik, kupa ~%34 genişlik | 150 (uzun ekranda 165'e kadar), kupa 120×132 |
| Play Ranked | 64 | 64–68 |
| 2×2 kart | 74–76 | 76–86 |
| Local Tasks | 54 | 56–62 |
| Profil kahraman kartı | 110 | 112–122 |
| Günlük Mücadele kartı | 118 | 118–130 |
| Liste satırları | 41–42, aralık 8 | 44–50, aralık 7.5–12 (spec min 44) |
| Alt menü | ~72 | 74 |

## 3. Tasarım sistemi — `ArenaPremiumTheme`

`ui/design_system/arena_premium_theme.gd`: spec'teki tüm renkler (BG `#090C1D` … altın `#FFD34D`, kenarlıklar), boşluk/yarıçap/tipografi tokenları (mantıksal birim), `px()` ölçekleyici, önbellekli font varyasyonları (kalın, italik, sıkıştırılmış), yüzey ön ayarları (`hero_purple`, `ranked_teal`, `tile_card`, `profile_hero`, `daily_hero`, `list_row`, `purple_button`, `mint_button`), bağlantı durumu eşlemesi `connectivity()` ve uzun ekran uyarlaması `fit_tall()`.

Tipografi: projenin mevcut fontu (Godot varsayılanı Open Sans SemiBold; Türkçe karakterleri tam destekliyor). Kalınlık `variation_embolden`, ARENA başlığı için italik eğim, 2×2 başlıklar için hafif sıkıştırma + negatif harf aralığı. Yeni font eklenmedi (lisans riski yok).

## 4. Bileşenler (`ui/components/premium/`)

| Bileşen | Görev |
|---|---|
| `premium_card.gdshader` | Tek geçiş: yuvarlatılmış gradyan dolgu, iki ışık noktası, çapraz ışınlar, **neon kenarlık + iç parıltı (NeonBorder)**, yumuşak dış parıltı |
| `PremiumSurface` | Shader'ı çizen dekoratif Control (`MOUSE_FILTER_IGNORE`) |
| `GradientCard` | Kart kabuğu: yüzey + dolgu slotu + isteğe bağlı tüm kartı kaplayan buton, basınca 1.0→0.97 ölçek (120/180 ms) |
| `NeonButton` | Hap biçimli CTA (mor / nane), açık kenarlık, iç üst parlama, basınca vurgu |
| `PremiumProgressBar` | `ProgressBar` alt sınıfı: koyu ray, iki renkli gradyan dolgu, parıltı, artışta animasyon |
| `IllustratedIcon` | Şeffaf 2.5D illüstrasyon, opsiyonel aydınlatılmış zemin, yumuşak parıltı nabzı |
| `StatusPill` | LIVE, Seviye, Seri, bağlantı rozetleri |
| `PremiumNavigationItem` | Alt menü öğesi: aktifken camgöbeği ikon/etiket, koyu teal aydınlatılmış hap, alt çizgi + parıltı |
| `premium_backdrop.gdshader` + `PremiumBackdrop` | Stadyum ışınları, renk havuzları, az parçacık; `arena` / `progression` varyantları |

`HeroCard` ayrı sınıf yerine `SeasonHeroCard` (Arena) ve `ProgressionDashboardView.profile_hero/daily_hero` olarak uygulandı.

## 5. Varlıklar (`assets/arena/`, 22 SVG)

season_trophy, ranked_crown, leaderboard_trophy, duel_swords, friends_group, daily_calendar, calendar_cyan, weekly_calendar, local_clipboard, laurel, helmet_avatar, avatar_frame_octagon, target_hero, mission_target, reward_chest, profile_icon, flame, edit, calendar_small, arrow_right, chevron_right, play_solid.

Kaynak / lisans: hepsi bu iş için elle yazılmış özgün vektör çizimlerdir (`assets/arena/LICENSE.md`); üçüncü taraf çizim yok, referans ekran görüntüsü doku olarak kullanılmadı. 2.5D his gradyanlar, metalik vurgu çizgileri, şeffaf radyal parıltılar ve renkli hale ile verildi (Godot SVG içe aktarıcısı blur filtresi desteklemediği için). Dokular en fazla 512 px (test ediliyor). `artifacts/.gdignore` eklendi; ekran görüntüleri dışa aktarılan pakete girmez.

Birebir yakalanamayanlar: referanstaki kupa, kask ve hedef illüstrasyonları raster/3D render kalitesinde; SVG sürümleri aynı kompozisyon, renk ve ışık yönünü taşıyor ama malzeme detayı (yansıma, derinlik) daha sade.

## 6. Arena yeniden tasarımı

Sıra: başlık → sezon kartı → Play Ranked → 2×2 ızgara → Local Tasks → alt menü.

- Başlık: ortada italik kalın "ARENA" (beyaz→açık mor, mor parıltı), iki yanda camgöbeği defne, "Compete · Climb · Earn". Sağ üstte gerçek bağlantı durumu: **Online / Connecting / Signed out / Offline / Unavailable**. Oturum kapalı oyuncu artık "Offline" görmez (cihazda gerçek backend ile "Signed out" doğrulandı).
- Sezon kartı (`SeasonHeroCard`): sol büyük altın kupa (mor kaide, hafif parıltı nabzı), sağ sezon adı (`Season %d`), LIVE yalnızca `status == ACTIVE`, açıklama, takvim ikonlu kalan süre (yalnızca backend `remaining_ms` verirse), "Explore Season" mor hap buton. Durumlar: yükleniyor (aynı boyutta iskelet), aktif sezon, aktif sezon yok ("No active season" + "Coming soon", sahte LIVE/sayaç yok), oturum kapalı (aynı tasarım, kısa davet, buton "Sign in"), çevrimdışı/yapılandırılmamış (buton "Refresh" → `OnlineService.discover()`). Ayrı büyük giriş bandı kaldırıldı. Oyuncunun ligi/RP'si varsa açıklama satırına gerçek değer yazılır.
- Sayfalama noktaları: tek gerçek slayt olduğu için gösterilmiyor (spec gereği).
- Play Ranked: koyu yeşil aydınlatılmış zemin üstünde altın taç, nane/camgöbeği kenarlık; eligibility ve yönlendirme aynı (oturum yoksa Sign In, özellik kapalıysa köşede "Coming soon").
- 2×2: ikon başlığın **solunda**, sağ üstte küçük ok, en fazla 2 satır açıklama; uzun TR başlıklar sığana kadar küçülür (min 12.5). Bildirim rozeti yalnızca gerçek `/friends/summary` ve `/duels/summary` sayılarıyla, iki kısa nabız.
- Local Tasks: camgöbeği pano ikonu, açıklama, ok; `SceneRouter.progression(&"dashboard")`.

## 7. Oyuncu İlerlemesi yeniden tasarımı

`ProgressionDashboardView` (yalnızca sunum) + `progression_screen.gd` içinde dashboard dalı. Sıra: başlık → profil kartı → Günlük Mücadele → Daily Missions → Weekly Challenge → Achievements → Rewards → Player Profile → alt menü (Profil aktif).

- Başlık: daire içinde geri oku (44 dokunma alanı), ortada "Player Progression".
- Profil kartı: sekizgen neon çerçevede kuşanılmış avatar (varsayılan oyuncu için kask; satın alınmış avatar kendi çizimiyle; varsayılan dışı çerçeve üstüne bindirilir), görünen ad + düzenle ikonu (kart profil sayfasına gider, düzenleme orada), mavi Seviye hapı, kehribar/altın Seri hapı (alev), `earned / required XP` ve "X XP to Level N", animasyonlu camgöbeği→nane bar. Hesap `level_progress()` ile **seviye içi** yapılır. Not: referanstaki "145 / 230 XP" ömür boyu XP'den hesaplanmış; aynı cihazda gerçek değer "45 / 130 XP, Seviye 3 için 85 XP".
- Günlük Mücadele: camgöbeği takvim, başlık, kurallar gerçek moddan (`PROG_DAILY_RULES % DailyChallenge.ROUND_COUNT`), metinle çakışmayan mor/pembe hedef illüstrasyonu, oynat ikonlu nane "Open Challenge".
- Satırlar: sayaç ve ince bar gerçek veriden (0/3'te boş bar); Başarımlar altın; Ödüller yalnızca gerçekten alınabilir kayıt varsa "Ready to claim" rozeti gösterir; Player Profile camgöbeği.
- Diğer İlerleme sayfaları (görevler, haftalık, başarımlar, profil, ödüller) kapsam dışı; değişmedi.

## 8. Alt menü

`ArcadeBottomNavigation` tek ortak bileşen olarak kaldı (yeni denetleyici yok), görünümü tüm ekranlarda güncellendi: koyu lacivert yuvarlatılmış kabuk, ince mor-mavi kenarlık, eşit öğeler; pasif lavanta ikon + soluk beyaz etiket; aktif öğe teal aydınlatılmış hap + camgöbeği alt çizgi + parıltı, 200 ms geçiş. İlerleme dashboard'unda artık Profil aktif (`safe_screen.gd`).

## 9. Duyarlı tasarım

Kontrol edilen boyutlar (render alındı, `artifacts/os30/responsive/`): 360×640, 360×800, 390×844, 393×852, 412×915, 430×932, 462×798, 768×1024 (tablet), EN ve TR. Metin ve etkileşimli öğeler konteyner içinde; mutlak konum yalnızca dekoratif katmanlarda (rozet, parıltı) ve sağ üst bağlantı hapında (anchor). Kısa ekranlar kaydırır, alt menü sabit kalır. Uzun ekranlarda `fit_tall()` aralıkları ve kart yüksekliklerini spec üst sınırlarına kadar büyütür; tablette telefon sütunu ortalanır (en fazla 1180 px). Güvenli alan `SafeScreen` üzerinden korunuyor (test ediliyor).

## 10. Yerelleştirme

`i18n/en.po` ve `i18n/tr.po`'ya 34 yeni `OS30_*` anahtarı eklendi (spec'teki tüm EN/TR karşılıklar dahil: Arena, Yarış · Yüksel · Kazan, Dereceli Oyna, Sıralamalar, Düellolar, Arkadaşlar, Günlük Mücadele, Yerel Görevler, Oyuncu İlerlemesi, Günlük Görevler, Haftalık Mücadele, Başarımlar, Ödüller, Oyuncu Profili, Mücadeleye Başla; "Sezonu Keşfet" mevcut `ARENA_EXPLORE_SEASON`). Sahne/kodda sabit İngilizce metin yok. TR'de "Seviye {level} için {xp} XP" sırası için adlandırılmış yer tutucu (`String.format`) kullanıldı. Uzun TR metinler 360 genişlikte dahil taşmıyor.

## 11. Regresyon sonuçları

`./tests/run.sh` satırları tek tek çalıştırıldı (betik ilk hatada durduğu için):

| Test | Sonuç |
|---|---|
| **`smoke -- os30` (yeni)** | **135 PASS, 0 FAIL** |
| `smoke -- ui_redesign` | 41 PASS, 0 FAIL (alt menü yapısı korunuyor) |
| smoke (ana) | 713 PASS, 7 FAIL — HEAD'deki bilinen game-over/Survival/restart hataları |
| reload | 1 FAIL — bilinen |
| os09_daily | 1 FAIL — bilinen |
| os17_purchases | kaynak sızıntısı ERROR — bilinen |
| os19 / os20 / os21 | `--script` autoload derleme hatası — bilinen |
| Diğer tüm satırlar (matrix, feedback, sessions, os09–os29) | geçti |

Yeni hata eklenmedi. `os30` kapsamı: varlıkların yüklenmesi/eksik tespiti, EN/TR anahtarları, bağlantı eşlemesi (oturum kapalı ≠ çevrimdışı, sunucu hatası ayrı), seviye içi XP metni, alınabilir ödül sayımı, avatar çözümleme, sezon durumları (yükleniyor/aktif/bitmiş/yok/oturum kapalı/çevrimdışı), Arena bölüm sırası ve çakışmazlık (3 boyut + tablet ortalama + uzun ekran büyümesi), ranked açık/kapalı, bildirim rozeti, dekoratif katmanların dokunma almaması, genişlik taşması, nabız animasyonunun ekranla birlikte serbest kalması, İlerleme bölüm sırası/gerçek veri/XP barı/güvenli alan (EN+TR, 2 boyut), kuşanılmış avatar render'ı, 14 yönlendirme aksiyonu (oturumsuz çevrimiçi dokunuşlar Sign In'e gider) ve 4 alt menü hedefi.

## 12. Görsel karşılaştırma

Döngü: uygula → `tests/os30_capture.tscn` ile gerçek render (referansla aynı 462×798) → referans/önce/sonra/fark paneli → düzelt → tekrar (4 tur). Sonra Galaxy A53'e APK kuruldu ve gerçek backend ile ekran görüntüsü alındı.

Artefaktlar (`artifacts/os30/`): `arena_before.png`, `arena_after.png`, `player_progression_before.png`, `player_progression_after.png`, `arena_comparison.png`, `player_progression_comparison.png`, `device_arena_galaxy_a53.png`, `device_player_progression_galaxy_a53.png`, `responsive/`, referanslar.

Kaba ölçüm (92×160'a küçültülmüş görüntüde, referansa göre; bir "benzerlik yüzdesi" değildir, yalnızca yön göstergesidir):

| Ekran | Önce: ort. mutlak fark / parlaklık korelasyonu | Sonra |
|---|---|---|
| Arena | 28.9 / 0.08 | 21.2 / 0.52 |
| Oyuncu İlerlemesi | 27.6 / 0.20 | 23.8 / 0.42 |

Yakalamalarda yalnızca test dosyasında sabit bir sezon (Season 5, ACTIVE, 12g 14sa) ve özellik bayrakları kullanıldı; üretim kodunda fixture yok.

## 13. Performans

Kartlar başına tek shader geçişi; tam ekran blur yok; arka plan tek geçiş, `motion` uniform'u azaltılmış harekette 0. Sürekli animasyon yalnızca iki illüstrasyonda (kupa, hedef) yumuşak modulate nabzı; bildirim rozeti iki nabızdan sonra durur. SVG dokular paylaşılıyor (ResourceLoader önbelleği), en büyüğü 480 px. Font varyasyonları statik önbellekte. Tween'ler düğümle birlikte serbest kalıyor (test ediliyor). Cihazda gecikme veya takılma gözlenmedi; FPS ölçümü yapılmadı.

## 14. Kalan farklar

- İllüstrasyonlar SVG; referanstaki render kalitesindeki metal/kristal derinliği yok. Kupa formu (taç kenarlı kupa) referanstaki kalkan-taç kupaya benziyor ama aynı değil.
- Arka plan ışınları referanstan biraz daha sade; parçacıklar daha az.
- Font Open Sans; referans fontu daha dar, bu yüzden 2×2 başlıklar sıkıştırılmış varyasyonla sığdırılıyor.
- XP satırında referanstaki iki renkli "145 / **230 XP**" vurgusu tek renk.
- 1080×2400 gibi çok uzun telefonlarda kartlar spec üst sınırına kadar büyüdükten sonra Local Tasks ile alt menü arasında boşluk kalıyor (spec sınırlarını aşmamak için bilinçli).
- Referanstaki kırmızı "!" Daily Challenge rozetinin backend'de karşılığı yok; gösterilmiyor.

## 15. Sınırlamalar

- iOS cihazda çalıştırılmadı (bağlı cihaz yok); Android'de Galaxy A53 ile doğrulandı.
- Profil sayfası, görev/başarım/ödül alt sayfaları ve diğer Rekabet ekranları bu işin kapsamı dışında; yalnızca ortak alt menünün görünümü değişti.
- `ui_redesign` testi çıkışta Godot'un "leaked RID/ObjectDB" WARNING satırlarını basıyor (hata değil, run.sh'i düşürmüyor).

## 16. Değişen dosyalar

Yeni: `ui/design_system/arena_premium_theme.gd`, `ui/components/premium/*` (9 dosya), `ui/progression/progression_dashboard_view.gd`, `assets/arena/*` (22 SVG + LICENSE), `tests/os30_ui.gd`, `tests/os30_capture.gd/.tscn`, `artifacts/os30/**`, `artifacts/.gdignore`.

Güncellenen: `ui/competition/{competition_hub_screen,arena_header,arena_status_indicator,season_hero_card,ranked_play_card,competition_module_tile}.gd`, `ui/components/arcade_bottom_navigation.gd`, `ui/progression/progression_screen.gd`, `ui/safe_screen.gd`, `i18n/en.po`, `i18n/tr.po`, `tests/smoke.gd`, `tests/run.sh`.
