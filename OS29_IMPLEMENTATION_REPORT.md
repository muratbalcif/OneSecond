# OS-29 — Mağaza Yeniden Tasarımı ve Ürüne Özel Önizleme Sistemi

Durum: istemci tarafı tamamlandı. OS-29 testi ve mağazayla ilgili tüm kontroller geçiyor; `./tests/run.sh` OS-29 ile ilgisiz, HEAD'de de var olan hatalar nedeniyle tamamen yeşil değil (bkz. §8). Üretime dağıtım yapılmadı. Ürün ID'leri, fiyatlar, hak (entitlement) tanımları, satın alma sözleşmeleri ve backend (`backend/`) değiştirilmedi.

## 1. Analiz özeti

| Kaynak | Dosya |
|---|---|
| Mağaza ekranı | `scenes/cosmetic_shop.tscn`, `ui/cosmetics/shop_screen.gd` |
| Kozmetik katalog (120 ürün + 4 paket) | `data/cosmetics/catalog.tres`, `data/cosmetics/definitions/*.tres`, `data/cosmetics/bundles/*.tres` |
| Tema / şekil / efekt / ses varlıkları | `data/cosmetics/{themes,shapes,effects,sounds}/` |
| Gerçek para ürünleri (8) | `data/monetization/product_catalog.tres` |
| Envanter, cüzdan, kuşanma | `services/cosmetic_service.gd` (`owned`, `purchase`, `equip`, `loadout`) |
| SC satın alma onayı | `ui/cosmetics/purchase_sheet.gd` (değişmedi) |
| Mağaza satın alma / MZG Studio doğrulama | `MonetizationService.begin_store_purchase` → backend `monetization` (değişmedi) |

Kategori başına ürünler:

| Kategori | Adet | Önizleyici |
|---|---:|---|
| Tema | 15 | `ThemePreviewRenderer` — temanın gerçek renkleriyle mini oyun ekranı (arka plan, panel, zamanlayıcı, skor, butonlar, şekiller, başarı/başarısızlık durumu; *Tekrar Oynat* ile durum değişir) |
| Şekil | 10 | `ShapePreviewRenderer` — katalogdaki gerçek şekil kaplaması; normal / seçili / doğru / yanlış durumları, dokunarak geçiş |
| Efekt | 10 | `EffectPreviewRenderer` — oyundaki gerçek `FeedbackPlayer` üzerinden (`preview_pack`), *Efekti Dene* + dokunarak tekrar |
| Ses paketi | 5 | `SoundPreviewRenderer` — paket başına dalga ikonu, paketin **gerçekten sahip olduğu** olaylar (doğru, yanlış, tık, başlangıç, seviye, süre doldu) için Dinle; Durdur; tek ses; kapanınca durur; genel sessiz/ses seviyesine uyar |
| Avatar | 30 | `AvatarPreviewRenderer` — büyük avatar, profil kartı, liderlik satırı (mevcut çerçeveyle) |
| Profil çerçevesi | 15 | `FramePreviewRenderer` — oyuncunun mevcut avatarı üzerinde profil / liderlik / arkadaş görünümü |
| Unvan | 20 | `TitlePreviewRenderer` — kullanıcı adının altında, liderlik ve profil kartında |
| Rozet | 15 | `BadgePreviewRenderer` |
| Paket | 4 | `BundlePreviewRenderer` — içerik ızgarası, sahip olunanlar işaretli, sahip olunan sayısı, tasarruf (katalog fiyatlarından hesaplanır); bir ürüne dokununca kendi önizlemesi açılır, *Pakete Dön* ile geri |
| SC paketi | 4 (500 / 1.500 / 4.000 / 10.000) | `CoinPackPreviewRenderer` — artan görsel (küçük yığın → orta yığın → yığın+kristal → hazine sandığı), gerçek SC miktarı, fiyat **yalnızca mağazanın döndürdüğü yerelleştirilmiş fiyat**; yoksa "Kullanılamıyor" |
| Premium | 4 (Reklamsız, Premium Temalar, Premium Kozmetikler, Destekçi Paketi) | `PremiumPreviewRenderer` — kendi ikonu; Reklamsız: banner + geçiş reklamları kalkar, isteğe bağlı ödüllü reklamlar kalır; diğerleri yalnızca katalogdaki `entitlement_ids` listesini yerelleştirilmiş olarak gösterir |
| **Toplam** | **132** | **132 / 132 önizleme (%100)** |

## 2. İkonlar

- 132 ürünün 132'si için ürüne özel SVG ikon var: `assets/cosmetics/icons/<cosmetic_id>.svg` (120), `assets/shop/products/<product_id>.svg` (8), `assets/shop/products/bundle_<BUNDLE_ID>.svg` (4).
- Üretici: `tools/generate_os29_shop_icons.py` (deterministik; mevcut dosyaları birebir yeniden üretir).
- Bu turda düzeltilen ikonlar: `avatar_moon` (Godot'nun SVG motorunda boş görünüyordu → hilal), `avatar_neon` (`shape_neon` ile görsel olarak aynıydı → neon vizörlü kask), `avatar_crystal` (`shape_crystal` ile aynıydı → yüzeyli kristal kafa), `avatar_sun` (mavi → altın), ve bunu içeren `bundle_CYBER_COLLECTION`.
- İkon temas sayfası: `docs/screenshots/os-29/icon-contact-sheet.png` (üretmek için `tests/os29_icon_sheet.gd`).
- Emoji veya yer tutucu ikon yok; MD5 testiyle birebir kopya yok.

## 3. Ürün kartı

`ui/cosmetics/shop_product_card.gd`: 2 sütunlu `GridContainer`, büyük küçük resim, ad, nadirlik (rarity rengiyle), sahip olunma / kullanılıyor durumu, fiyat, *Önizleme* + *Satın Al / Kullan* butonları. Uzun açıklamalar önizlemede.

- Karta dokunmak önizlemeyi **bırakma anında** ve yalnızca 24 px'ten az hareket varsa açar; kaydırma hareketi önizleme açmaz (776e2e9'daki dokunma/kaydırma güvenilirliğiyle uyumlu, butonlar `MOUSE_FILTER_STOP`).
- *Satın Al* doğrudan satın almaz: mevcut `PurchaseSheet` onayını açar (yetersiz SC'de eksik miktar + *Daha Fazla SC*). *Kullan* doğrudan kuşanır.
- Düzeltilen hata: önizlemedeki *Satın Al*, onay sayfasını önizlemenin **arkasında** (görünmez ve dokunulamaz) açıyordu — `PurchaseSheet` mağazanın kanvas katmanında, önizleme ise 40. katmanda. Artık önizleme kapanıp onay sayfası açılıyor; testle korunuyor.

## 4. Önizleme diyaloğu

`ui/cosmetics/preview/product_preview_dialog.gd` (`ProductPreviewDialog`, veri güdümlü, tek merkezi bileşen): alt sayfa (bottom sheet), büyük görsel, ad, nadirlik + durum, açıklama, ikincil eylem (Tekrar Oynat / Efekti Dene / Pakete Dön), ana eylem (Satın Al / Kullan / Kullanılıyor / kilit yöntemi), Kapat. Bu turda önizleme alanı bir `VBoxContainer` oldu; uzun önizleyiciler artık başlığın üstüne taşmıyor.

## 5. Önizleme izolasyonu

- Önizleyiciler yalnızca `CosmeticService.theme_preview / shape_skin_preview / effect_pack_preview / sound_event_stream` okuma yardımcılarını ve `FeedbackPlayer.preview_pack` kancasını kullanır; aktif tema/avatar/çerçeve/yükleme değişmez.
- Cüzdan, envanter, başarım, XP, SC değişmez; backend'e istek yapılmaz. Satın alma yalnızca kullanıcı onayıyla mevcut akıştan geçer.
- Kapatınca: aktif önizleyicinin `cleanup()`'ı çağrılır, ses önizlemesi durur, düğümler serbest bırakılır. Testte doğrulanır (§8).

## 6. Performans

- `ShopProductIcons` doku önbelleği (aynı ikon bir kez yüklenir); önizleyiciler yalnızca diyalog açıkken ve tek seferde bir tane yaşar; efekt/tema animasyonu yalnızca aktif önizlemede işlenir.
- Bu turda bulunan sızıntı düzeltildi: `BundlePreviewRenderer` tasarruf etiketi, tasarruf yokken ağaca eklenmeden oluşturuluyor ve sızıyordu.
- Tüm 132 önizlemeyi açıp kapatan test headless ~1 sn'de, sızıntı uyarısı olmadan tamamlanıyor. Düşük seviye cihazda FPS ölçümü yapılmadı (bkz. §10).

## 7. Yerelleştirme

Tüm yeni metinler EN + TR (`i18n/en.po`, `i18n/tr.po`): Önizleme, Efekti Dene, Dinle, Durdur, Tekrar Oynat, Satın Al, Kullan, Kullanılıyor, Sahip Olundu, Paket İçeriği, Pakete Dön, Kapat, ses olay adları, hak açıklamaları (`SHOP_ENT_*`). `SHOP_SC_AMOUNT` yanlışlıkla "Skill Coins" diyordu → "%d SC". Test, dinamik anahtarların (nadirlik, kilit yöntemi, ses olayları, ürün adları, haklar) iki dilde de bulunduğunu doğrular.

## 8. Testler

`tests/os29_shop_preview.gd` (`run.sh` içinde) şunları doğrular:

- Katalog kapsamı: her aktif üründe ikon + önizleme varlığı; eksik varlık tespiti; MD5 ile birebir kopya ikon tespiti (132 benzersiz).
- Her kozmetik için özel önizleyici yüklenir (yedek ikon yok); tema/şekil/efekt/ses kaynakları doğru ID'yle yüklenir.
- Efekt: her paket için *Tekrar Oynat* gerçek `FeedbackPlayer`'da efekt başlatır.
- Ses: her paketin en az bir çalınabilir olayı var; kapatınca önizleme durumu temizlenir.
- Paket: içerikteki ürüne gitme ve *Pakete Dön*.
- SC paketi: mağaza yokken fiyat "Kullanılamıyor" ve buton devre dışı (sabit fiyat gösterilmez).
- İzolasyon: tüm önizlemelerden sonra cüzdan ve yükleme değişmemiş.
- Kart: kaydırma sürüklemesi önizleme açmaz; dokunma açar.
- Önizlemeden *Satın Al* → önizleme kapanır, onay sayfası görünür.
- EN/TR anahtar kapsamı; mağaza ızgarası 2 sütun.
- Mevcut regresyonlar: `tests/shop_purchase.gd` (satın alma, onay sayfası, yetersiz SC, dokunma filtreleri), `os11_*`, `os12_*`, `os17_purchases.gd` (satın alma doğrulama), `os11_inventory.gd` (envanter).

### Sonuçlar (2026-12-04, Godot 4.7.2, headless)

`run.sh` ilk hatada durduğu için her adım ayrıca koşturuldu ve temiz bir HEAD kopyasıyla karşılaştırıldı.

| Adım | Bu çalışma | HEAD (c33d584) |
|---|---|---|
| `os29_shop_preview` | ✅ 132 ürün, 132 benzersiz ikon, 0 hata | ✅ (daha az kontrol) |
| `ui_redesign` (mağaza sürükleyerek kayar) | ✅ | ❌ — önceki OS-29 commit'indeki tam genişlik banner butonu ve STOP kartlar sürüklemeyi engelliyordu |
| `os12_ui` (mağaza fiyatı yokken buton devre dışı ve "Kullanılamıyor") | ✅ | ❌ |
| `smoke` → mağaza kontrolleri (`shop_purchase.gd`: satın alma, onay sayfası, yetersiz SC, dokunma filtreleri) | ✅ 3/3 | ❌ derlenmiyor (`purchase()` coroutine) ve `smoke` takılıyor |
| Diğer 36 adım (`os11_*`, `os12_*` satın alma/hak/çevrimdışı/reklam, `os22`–`os28`…) | ✅ | karşılaştırılmadı |
| `smoke` — oyun sonu / Survival sonucu / yeniden oyna akışı (7 kontrol) | ❌ | ❌ (aynı hatalar) |
| `reload` — süre/rekor kalıcılığı (`smoke` oyun sonu akışına bağlı) | ❌ | ❌ |
| `os09_daily` — gece yarısı challenge ID | ❌ | ❌ |
| `os17_purchases` — çıkışta 17 kaynak sızıntısı (monetization servisleri) | ❌ | ❌ |
| `os19_competition`, `os20_ranked`, `os21_daily` — `--script` modunda `SceneRouter`/`SaveService` derleme hatası | ❌ | ❌ |

OS-29 kapsamındaki hiçbir test başarısız değil; kalan hatalar oyun sonu akışı, günlük görev, sıralama ve monetization servis temizliğiyle ilgili ve OS-29 öncesinden geliyor.

Ekran görüntüleri (`docs/screenshots/os-29/`, EN + TR, 405×860): mağaza ızgarası, tema, şekil, efekt, ses, avatar, çerçeve, unvan, paket, SC paketi, Reklamsız önizlemeleri. Yeniden üretmek için:

```
godot --path . res://tests/os29_capture.tscn -- /mutlak/çıktı/klasörü
```

## 9. Bu turda değişen dosyalar

- `ui/cosmetics/shop_product_card.gd` — dokunma/kaydırma ayrımı
- `ui/cosmetics/shop_screen.gd` — kart butonu doğrudan Kullan / onaylı Satın Al; önizlemeden satın alırken önizleme kapanır; kuşanınca önizleme güncellenir
- `tests/shop_purchase.gd` — `CosmeticService.purchase()` artık coroutine; test `await` etmediği için derlenmiyor ve tüm `smoke` adımını düşürüyordu (HEAD'de de mevcut); onay sayfası yerleşim kontrolünden önce cüzdan 180 SC'ye tamamlanıyor
- `ui/cosmetics/shop_product_card.gd` — kart gövdesi `MOUSE_FILTER_PASS` (sürükleme kaydırmaya gider), mağaza fiyatı yokken buton "Kullanılamıyor"
- `ui/cosmetics/shop_screen.gd` — banner'da fiyat + Önizleme alt satırda; ortası sürüklenebilir
- `ui/cosmetics/preview/product_preview_dialog.gd` — container önizleme alanı, ikincil buton görünürlük hatası, paketten ürüne gidip dönme
- `ui/cosmetics/preview/effect_preview_renderer.gd` — gerçek `FeedbackPlayer` ile oynatma
- `ui/effects/feedback_player.gd` — autoload'lar yol ile çözülür (davranış aynı)
- `ui/cosmetics/preview/{bundle,premium,sound,frame,theme,shape,coin_pack}_preview_renderer.gd` — sızıntı, yerelleştirilmiş haklar, yalnızca mevcut ses olayları, boyutlar
- `tools/generate_os29_shop_icons.py` + 5 SVG
- `i18n/en.po`, `i18n/tr.po`
- `tests/os29_shop_preview.gd`, yeni `tests/os29_capture.{gd,tscn}`, `tests/os29_icon_sheet.gd`, `docs/screenshots/os-29/`

## 10. Bilinen eksikler

- Gerçek para satın alma istemcide kapalı (`DisabledPurchaseProvider`): SC paketleri ve premium ürünler "Kullanılamıyor" gösterir; mağaza fiyatı gelince otomatik görünür. Android/iOS cihazda doğrulanmadı.
- Görsel benzerlik (aynı olmayan ama birbirine çok benzeyen ikonlar) otomatik testte yok; temas sayfasıyla elle kontrol edildi. `effect_default` ve `effect_gold_spark` ikonları zayıf (ayırt edilebilir ama sade).
- Düşük seviye cihazda kaydırma FPS'i ölçülmedi; Android ve iOS'ta ayrıca test edilmeli.
- Ses çalma testi headless'ta gerçek ses çıkışını doğrulamaz; çalınabilir akış varlığını ve kapanışta temizliği doğrular.
