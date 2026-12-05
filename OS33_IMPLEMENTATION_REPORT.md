# OS-33 — Player Profile & Customize Premium Redesign: Uygulama Raporu

Referanslar: `artifacts/os33/reference_profile.webp`, `artifacts/os33/reference_customize.webp`.
Ana iş `82b5ba4` commit'inde. Sonradan yapılan düzeltmeler (kart taşması, buton metni sığdırma, premium önizleme,
testler) çalışma ağacında, commit edilmedi.

## 1. Değişen Dosyalar

| Dosya | Değişiklik |
|---|---|
| `ui/progression/profile_view.gd` (yeni) | Profil yapı taşları: header, hero, hızlı kartlar, Quick Stats, başarım vitrini, Edit Profile, hesap kartı |
| `ui/progression/progression_screen.gd` | Profil sayfası ProfileView ile kuruluyor; `secondary` Back, rozet detayı, yüksekliği ekrana sığdırma |
| `ui/progression/progression_dashboard_view.gd` | Varsayılan avatar `hooded_avatar`; profil girişleri `SceneRouter.profile(true)` |
| `services/scene_router.gd` | `profile(secondary)`: ilerleme ekranından açılınca Back gösterilir |
| `ui/cosmetics/cosmetic_product_card.gd` (yeni) | Customize kartı: 4 durum, tek Preview + tek aksiyon, buton metnini sığdırma |
| `ui/cosmetics/shop_screen.gd` | `customization` sayfası: header + cüzdan, hero, kategori çipleri, 2+ sütun grid, sayfa genişliği sabitleme |
| `ui/components/premium/premium_wallet_pill.gd` (yeni) | SC bakiyesi + "+" (SC paketlerini açar, para vermez) |
| `ui/cosmetics/preview/product_preview_dialog.gd` | Premium neon alt sayfa; içerik kadar yükseklik |
| `ui/design_system/arena_premium_theme.gd` | `PROFILE_ASSETS`, `CUSTOMIZE_ASSETS` ve klasör çözümleme |
| `assets/profile/*`, `assets/customize/*` | Projeye özel SVG çizimler + `LICENSE.md` |
| `i18n/en.po`, `i18n/tr.po` | OS33 anahtarları (20 adet), TR terimleri (Kullan / Kullanılıyor / Önizleme / Sahip Olundu / Özelleştir) |
| `tests/os33_profile_customize.gd` (yeni), `tests/smoke.gd`, `tests/run.sh` | `os33` test paketi |
| `tests/os33_capture.gd/.tscn` (yeni) | Ekran görüntüsü aracı (yalnızca geçici kayıt + fixture) |
| `tests/os30_ui.gd`, `tests/os31_settings.gd` | Yeni varsayılan avatar ve Settings kartına uyarlandı |

## 2. Profil Ekranı

- **Header:** Ortada "Player Profile", sağda yuvarlak Settings butonu. Alt menüden açılınca Back yok; ilerleme panosundan açılınca Back var.
- **Hero:** Altıgen neon avatar çerçevesi ve düzenleme rozeti; gerçek ad, seviye, seri ve XP; seviye içi XP çubuğu; mor taç süsü.
- **Hızlı kartlar:** Statistics (mavi), Customize (altın palet), Settings (mint).
- **Quick Stats:** 4 karo, kaydedilmiş profil alanlarından: doğru tur, oyun, en iyi seri, toplam XP. Sahte "Wins" yok. Dar ekranda 2×2.
- **Başarımlar:** En fazla 5 altıgen rozet. Önce gerçek açılanlar (en yeniden eskiye), sonra hedefe en yakın kilitliler. Kilitlide kilit simgesi var. Dokununca detay açılır ve hiçbir şey verilmez. "View All" Achievements'ı açar.
- **Misafir daveti:** "Save your progress across devices." / "İlerlemeni farklı cihazlarda koru." ile Sign In ve Create Account (OS-28 akışı). Giriş yapmış oyuncuda hesap ve senkron durumu gösterilir.

## 3. Customize Ekranı

- **Header:** Back, başlık ve SC cüzdan pili. "+" var olan SC paket ekranını açar.
- **Hero:** "Personalize Your Game", palet+fırça çizimi.
- **Kategori çipleri:** All + 8 kategori; her birinin kendi ikonu var. Seçili çip turkuaz, görünür alana kaydırılır. Dokunma alanı 44 pt.
- **Ürün grid'i:** 2 sütun (tablette 4'e kadar). Solda önbellekli küçük resim; sağda ad, nadirlik ve durum pili; altta Preview ve aksiyon.
- **Kart durumları:** Equipped (mint kenar, sağ üstte tik), Owned (Equip), Purchasable (altın SC fiyat pili, katalogdan), Locked (gerekçe sarılarak yazılır).
- **Buton metinleri:** Yazı boyutu 12'den 8.5'e kadar küçülür. Uzun TR metinde önce ikon gizlenir, harf kesilmez.
- **Geri:** Back Profile'a döner; alt menüde Shop sekmesi seçili kalır.

## 4. Önizleme Diyaloğu

Koyu mor yüzey, neon mor kenar ve gölge. Çerçeveli sahne; başlık, nadirlik/sahiplik satırı, açıklama; ana aksiyon, Replay/Try ve Close.
Diyalog yalnızca sinyal yayar: Equip/Buy kararını ekran verir. Kapatınca renderer temizlenir ve ses önizlemesi durdurulur.
Test, önizlemenin envanteri, kuşanımı ve cüzdanı değiştirmediğini doğrular.

## 5. Veri ve İş Kuralları

- Yeni servis, cüzdan, satın alma yöneticisi veya kimlik doğrulama mekanizması eklenmedi: `CosmeticService`, `PlayerProgression`, `OnlineService`, `SceneRouter` kullanıldı.
- Ürün ID'leri ve satın alma sözleşmesi değişmedi.
- Buy önce onay penceresini açar; sahiplik ancak `CosmeticService.purchase` başarıyla dönünce görünür.
- Sahip olunmayan üründe hiçbir zaman Equip gösterilmez.
- Fiyatlar katalogdan gelir, sabit değer yok.

## 6. Görseller ve Lisans

`assets/profile/` ve `assets/customize/` altındaki SVG'ler proje için koddan üretildi. Üçüncü taraf görsel ya da emoji yok; ayrıntı her klasörün `LICENSE.md` dosyasında.
Referans görüntü doku olarak kullanılmadı.

## 7. Testler

`./tests/run.sh` satır satır çalıştırıldı:

| Paket | Sonuç |
|---|---|
| os33 (yeni) | **0 hata** |
| os31 | **0 hata** (Settings kartına uyarlandıktan sonra) |
| ui_redesign, os30, matrix, feedback, sessions, os11_*, os12_*, os16, os20_1, os22–25, os27, os28 | geçti |
| smoke (game over / survival ×4), reload ×3, os09_daily, os17 (kaynak sızıntısı), os19/os20/os21 (derleme) | **Bilinen, önceden var olan hatalar.** OS-33 ile ilgisiz |

Bu tabloda smoke dört satır gösteriyor; daha önceki notlarda bu sayı ×7 olarak geçiyordu.

os33 paketinin kapsamı:
- Varlıklar ve küçük resimler
- EN/TR anahtarları
- Vitrin sıralaması ve yeni oyuncu
- Quick Stats bağları ve XP çubuğu
- Kart durumları: unowned'da Equip yok, tek Preview / tek aksiyon, katalog fiyatı
- Profil düğümleri, misafir ve giriş yapmış durumları
- Kilitli rozet: kilit simgesi, detay açılır, ödül verilmez
- Back davranışı
- Kategori filtreleme ve çipin görünür alana kaydırılması
- Önizleme izolasyonu
- Satın alma: onaydan önce sahiplik yok, tek seferlik ücret, yetersiz bakiye, tekrar satın alma
- Equip → Equipped
- 360/390/430/820 genişlikte EN/TR: 44 pt dokunma alanı, taşma yok, buton metni kesilmiyor
- Tablet grid'i
- Rotalar: Customize, SC "+", Customize'dan geri dönüş, Settings, View All

**Çevrimiçi satın almanın çevrimdışı yolu bu pakette çağrılmadı** (ağa çıkma riski). Mevcut `purchase_online` hata eşlemesi değiştirilmedi.

Fiziksel cihaz testleri: Android **NOT RUN**, iOS **NOT RUN**.

## 8. Görsel Karşılaştırma

Ekran görüntüleri gerçek Godot render'ı (390×844). Profil ve Customize, geçici kayıt ve yalnızca yakalama aracında tanımlı fixture ile alındı (145 XP, 7 doğru tur, 3 başarım, 2 sahip olunan ürün). Bu değerler oyuna girmez.

- `profile_comparison.png`, `customize_comparison.png`: referans / önce / sonra
- `profile_before.png`, `profile_after.png`, `profile_guest.png`, `profile_authenticated.png`, `profile_tr.png`
- `customize_before.png`, `customize_after.png`, `customize_themes/shapes/effects/sounds/avatars/frames/titles/all.png`, `customize_preview.png`, `customize_tr.png`
- `small_screen.png` (360×640)

Yapı, renk dili, kart oranları ve hiyerarşi referansa yakın. Benzerlik yüzdesi verilmiyor.

**Kalan farklar:**
- Referansta kartlar biraz daha kompakt ve yazılar biraz küçük. Bizde 44 pt dokunma kuralı ve EN/TR sığdırma nedeniyle butonlar ve satırlar daha yüksek.
- Referanstaki "Wins" karosu yerine gerçek veri olan "Correct" kullanıldı.
- Shop sayfası hâlâ eski `ShopProductCard` ile çalışıyor (kapsam dışı).

## 9. Bilinen Sınırlamalar

- Başarım detayı ayrı bir sayfa değil, diyalog olarak açılıyor.
- Önizleme diyaloğu Shop sayfasıyla ortak; yeni stil orada da görünür.
- `tests/os33_capture.gd`, ortam değişkeni (`OS33_DUMP`) ile açılan bir hata ayıklama dökümü içeriyor. Yalnızca araçta, oyunu etkilemez.
