# OS-31 — Premium Ayarlar Ekranı: Uygulama Raporu

OS-31 ve OS-32 birlikte geldiği için ikisi tek bir yapıda uygulandı. OS-31 referans görseli (Oyun Ayarları), OS-32'nin mimarisinde **Oyun Ayarları** sayfası oldu. Ana **Ayarlar** ekranı ise OS-32'nin istediği gezinme merkezi (hub) oldu. Hesap ve Güvenlik tarafı `OS32_IMPLEMENTATION_REPORT.md` dosyasında anlatılıyor.

Commit atılmadı, production'a dağıtım yapılmadı.

## 1. Mevcut Ayarlar Analizi

- `scenes/settings.tscn`, `MenuScreen` (`ui/menu_screen.gd`, `Page.SETTINGS`) ile çalışıyordu. Ekranda düz `ArcadeSwitch` anahtarlar, `OptionButton` (dil, efekt yoğunluğu), `DurationSelector` ve 4 `VolumeSettingRow` vardı. Alt menü de görünüyordu.
- Tercihleri `SettingsService` saklıyor (`SaveStore` alanları: `sound`, `music_enabled`, `haptics`, `time_warnings`, `effect_intensity`, dört ses seviyesi, `round_duration_ms`, `one_handed`, `high_contrast`, `reduced_motion`, `language`). `adaptive_practice` yalnızca oturum boyunca tutulan bir değer.
- "Zorluk" diye bir ayar yok. Oyunun zorluğu **tur süresi** (1–5 sn, `RoundDuration.VALUES`).
- "Süreyi Göster" ve "Puanı Göster" ayarları hiç yok (aşağıda açıklandı).
- Sabit "Synced" yok. Gerçek durum `OnlineService.sync_status` ile geliyor.

## 2. Referans Görsel Analizi

- **Telefon alanı:** 770 px, yani 390 mantıksal birim (ölçek ≈ 1,97).
- **Hero:** ≈ 88 birim yükseklik, sağında ≈ 76 birimlik 2.5D dişli.
- **Bölüm başlıkları:** renkli ikon + kalın başlık. "Game" ve "Account" beyaz, "Gameplay" ve "Support" açık mor.
- **Paneller:** her bölüm tek, ince mor neon kenarlıklı bir panel. Satırlar arasında ince ayraç var, son satırdan sonra yok.
- **Satır yüksekliği:** referansta ≈ 32 birim. Spec en az 44 istediği ve 44 birim dokunma hedefi zorunlu olduğu için 44 kullanıldı.
- **Arka plan:** başlık çevresinde camgöbeği/mor çapraz ışınlar, içerik alanı koyu, altta mor bir pus.

## 3. Yeniden Kullanılan OS-30 Bileşenleri

- `ArenaPremiumTheme`: renkler, `px()`, fontlar, ikon/etiket yardımcıları. Yalnızca ayar kontrolleri için genişletildi (aşağıda).
- `GradientCard`, `PremiumSurface` (tek shader ile gradyan, kenarlık, parıltı), `NeonButton`, `IllustratedIcon` (hero için yavaş "nefes" parıltısı), `PremiumBackdrop` (yeni `settings` varyantı).
- `ProgressionDashboardView.header()`: başlık ve geri tuşu parametreli hale getirildi, ekranlar arasında ortak kullanılıyor.
- `DurationSelector` ve `VolumeSettingRow` olduğu gibi yeniden kullanıldı. Ses kaydırıcılarının sürüklerken önizleyip bırakınca kaydetme davranışı korundu.

**Tema eklemeleri:** `TOGGLE_ON` #30D982, `TOGGLE_OFF` #343B52, `DIVIDER`, `SUCCESS`, `WARNING` #FBBF24, `DANGER` #FB527D, `settings_hero()`, `settings_section()`, `danger_button()`, `SETTINGS_ASSETS`.

## 4. Ayarlar Hero Kartı

- Bileşen: `ui/settings/settings_hero_card.gd` (`SettingsHeroCard`).
- **Sol taraf:** neon dişli ikonu, başlık ve açıklama. Uzun başlıklar 20'den 16 birime kadar küçülerek tek satırda kalıyor.
- **Sağ taraf:** genişliğin yaklaşık %30'u kadar `gear_hero.svg` (kalkan için `shield_hero.svg`). Metnin altına girmiyor.
- **Görünüm:** koyu mor gradyan, camgöbeğinden macentaya kenarlık, çapraz ışın ve dış parıltı.
- **Hareket:** azaltılmış hareket kapalıyken çizim yavaşça parlıyor.
- **İsteğe bağlı:** ok işaretiyle tüm kart tek bir buton olabiliyor (hub'da böyle).

## 5. PremiumToggle

- Bileşen: `ui/components/premium/premium_toggle.gd`.
- **Açık:** yeşil iz, sağda beyaz başparmak, üstte iç parlama ve hafif yeşil gölge.
- **Kapalı:** koyu arduvaz iz, solda soluk başparmak.
- **Boyut:** 46×26 birim, başparmak ≈ 21 birim çapında.
- **Animasyon:** 150 ms, kübik. Başparmak kayarken iz rengi geçiş yapıyor. Azaltılmış hareket açıkken anında değişiyor.
- **Dokunma:** anahtar yalnızca görsel (`MOUSE_FILTER_IGNORE`), dokunmayı satır alıyor. Satıra ya da anahtara dokunmak değeri tam bir kez değiştiriyor (testli).
- **Başlangıç değeri:** kayıtlı ayardan okunuyor. Kapalı durumun görüntüsü: `artifacts/os31/settings_toggles_off.png`.

## 6. Gruplanmış Ayar Bölümleri

- **`SettingsSection`:** renkli ikon, kalın başlık ve tek bir neon panel. `add_row()` satırların arasına 1 birimlik ayraç ekliyor, son satırdan sonra eklemiyor.
- **`SettingsRow`:** tüm satır tipleri tek bileşende.
  - Tipler: gezinme (ok), anahtar, değer, durum çipi, aksiyon, tehlike (`danger()`).
  - Alt yazı, yükleniyor durumu (`set_loading`), etkin/pasif durumu.
  - Basılınca vurgu; ok işareti 3 birim kayıyor.
  - Erişilebilirlik adı başlık + değer + durum + Açık/Kapalı'dan oluşuyor.
  - Uzun TR metinde satır büyüyor, metni kırpmıyor.
- **`SettingsDialog`:** dil, efekt ve tur süresi seçicileri ile onay pencereleri. Arka plan kararıyor, kart yumuşakça beliriyor, Geri tuşu önce diyaloğu kapatıyor.
- **`SecurePasswordField`:** her alanın kendi göster/gizle düğmesi var.

## 7. Oynanış Ayarları

Oyun Ayarları sayfası (`settings_screen.gd` → `_game()`):

- **Oyun:**
  - Ses Efektleri (`sound`), Müzik (`music_enabled`), Titreşim (`haptics`).
  - Görsel Efektler. Mevcut 3 kademeli `effect_intensity` (Minimal/Standart/Gelişmiş) seçicide gösteriliyor. Açıklamada cevap geri bildiriminin kapanmadığı yazıyor.
- **Oynanış:**
  - **Tur Süresi:** değer satırı, `DurationSelector` içeren bir seçici açıyor. Sahte bir "Normal" zorluk eklenmedi.
  - Süre uyarı sesleri, Uyarlanabilir alıştırma, Tek elle oyna.
- **Ses Düzeyi:** Genel, Efekt, Arayüz ve Müzik kaydırıcıları.
- **Erişilebilirlik:** Azaltılmış hareket, Yüksek kontrast.

**Rekabet kuralları:** tur süresi seçicisi "Dereceli, Günlük ve Düellolar kendi kurallarını kullanır" uyarısını gösteriyor. Bu oyuna yeni bir kısıt eklemiyor, zaten var olanı belirtiyor: dereceli, günlük ve düello biletleri süreyi sunucudan alıyor (`RankedTicket`, `daily_challenge`). Oyun başladıktan sonra tercihin değişmesi aktif turu etkilemiyor (os05 testi).

**Uygulanmayanlar:**
- **Süreyi Göster:** bu oyunda geri sayım oyunun kendisi; gizlemek oynanışı bozar ve rekabet modlarında zaten zorunlu.
- **Puanı Göster:** yeni bir HUD özelliği ve kayıt şeması değişikliği gerektiriyor; bu iş kapsamında yapılmadı.

Spec işlevsiz anahtar eklemeyi yasakladığı için ikisi de eklenmedi.

## 8. Hesap Entegrasyonu

Ayrıntılar OS-32 raporunda.

- Hub'daki "Hesap ve Güvenlik" kartı gerçek hesap durumunu gösteriyor: "reflex_ace olarak giriş yapıldı", "Oturum yok", "Misafir" ya da "Çevrim içi hizmetler kullanılamıyor".
- Misafir oyuncular mevcut OS-28 giriş, kayıt veya yükseltme ekranlarına gidiyor.

## 9. Cloud Sync Entegrasyonu

- `SettingsScreen.sync_state()` gerçek durumları eşliyor: Senkronize, Senkronize Ediliyor, Bekliyor, Çevrim dışı, Başarısız, Giriş Gerekli, Kullanılamıyor.
- "Senkronize" yalnızca o oturumda başarılı bir senkronizasyondan sonra gösteriliyor.
- `OnlineService.last_sync_unix` eklendi. Yalnızca bellekte tutuluyor, hesap değişince sıfırlanıyor.
- `run_cloud_sync()` artık senkronizasyon sürerken ikinci isteği yok sayıyor.

## 10. Destek ve Yasal Bağlantılar

- **Yardım ve SSS:** uygulamanın gerçek işleyişini anlatan 4 soru-cevap ve "Eğitimi Tekrar Oyna".
- **Bize Ulaşın, Gizlilik Politikası, Hizmet Koşulları:** `application/config/support_url`, `privacy_policy_url` ve `terms_url` proje ayarlarından okunuyor.
  - **Bu üç ayar şu an tanımlı değil.** Satırlar devre dışı ve "Ayarlanmadı" çipi gösteriyor; hiçbir adres uydurulmadı.
  - Koşullar satırı ayar yoksa hiç gösterilmiyor.
  - **Yayın engelleyici:** destek adresi ve gizlilik politikası adresi yayından önce `project.godot` içine eklenmeli.
- **Gizlilik Seçenekleri:** mevcut UMP akışı (`MonetizationService.show_privacy_options`). Sağlayıcı yoksa devre dışı.
- **Hakkında:** Reflex Rush, `application/config/version` değeri (şu an 1.0.7), MZG Studio, telif ve lisanslar (`ABOUT_LICENSES`).
  - Build numarası çalışma anında okunamıyor (yalnızca `export_presets.cfg` içinde, `version/code=8`), bu yüzden gösterilmiyor.
- **Gizlilik ve Koşullar:** veri özeti, politika ve koşul bağlantıları, gizlilik seçenekleri ve hesap silme bilgisi.

## 11. Profil Ekranı Temizliği

- **Profil sayfası** (`progression_screen.gd` → `_profile`) artık yalnızca şunları içeriyor: avatar, ad, seviye, XP, seri, hesap durumu, hızlı aksiyonlar (İstatistikler, Özelleştir, Ayarlar) ve "Profili Düzenle".
- **Ad düzenleme ve avatar seçimi** yeni `edit_profile` sayfasına taşındı. Kod ve davranış aynı.
- **Ayrıntılı istatistikler ve mod–süre rekorları** İstatistikler ekranına (`statistics_screen.gd`) taşındı.

## 12. Ayarların Kalıcılığı

- Yeni bir ayar yöneticisi ya da dosya eklenmedi. Tüm satırlar `SettingsService`/`SaveStore` üzerinden yazıyor.
- Kayıt anahtarları ve profil sürümü değişmedi.
- Uygulama yeniden başlatıldığında değerler korunuyor (testli).
- Hatalı ya da eksik değerler mevcut `SaveStore` doğrulamasıyla varsayılana dönüyor (os07 testleri yeşil).
- Hesaba bağlı tercihler (dil, kontrast, hareket, tek el, tur süresi) mevcut Cloud Sync sözleşmesiyle senkronize ediliyor. Ayarlar ekranı sunucunun yetkili olduğu verilere yazmıyor.

## 13. Oluşturulan Görseller

`assets/settings/` klasöründe 47 SVG var:

- **Büyük çizimler:** `gear_hero` (9 katmanlı ekstrüzyonlu 2.5D dişli, camgöbeği–macenta kenar, parıltı) ve `shield_hero` (mor metalik kalkan, kilit).
- **İkonlar:** 32 birimlik çizgi ikonlar, tutarlı çizgi kalınlığı (2.2). Spec tablosundaki tüm eşlemeler: dişli, gamepad, hoparlör, nota, titreşim, pırıltı, hedef, kronometre, çubuk grafikler, oyuncu, kalkan-onay, bulut-onay, küre, altın geri yükleme, can simidi, belgeler, zarf, bilgi.
- **Hesap ekranları için ek ikonlar:** kilit, altın anahtar, cihazlar, indir, kırmızı çöp, çıkış, zil, göz/göz-kapalı, kopyala, senkron.

Emoji kullanılmadı. Referans görsel hiçbir yerde doku olarak kullanılmadı.

## 14. Görsel Kaynakları ve Lisans

Tüm SVG'ler bu proje için çizilmiş özgün işler (`assets/settings/LICENSE.md`). Üçüncü taraf ikon ya da sanat kullanılmadı.

## 15. Değişen Dosyalar

**Yeni:**
- `ui/settings/settings_screen.gd`, `settings_row.gd`, `settings_section.gd`, `settings_hero_card.gd`, `settings_dialog.gd`, `secure_password_field.gd`
- `ui/components/premium/premium_toggle.gd`
- `assets/settings/*` (47 SVG + LICENSE.md)
- `tests/os31_settings.gd`, `tests/os31_capture.gd`, `tests/os31_capture.tscn`
- `artifacts/os31/*`, `artifacts/os32/*`

**Değişen:**
- `scenes/settings.tscn` (yeni betik)
- `services/scene_router.gd` (`settings(page)`)
- `ui/safe_screen.gd` (Ayarlar'da alt menü yok; `edit_profile` için Profil sekmesi aktif)
- `ui/menu_screen.gd` (eski ayar kodu silindi)
- `ui/design_system/arena_premium_theme.gd`
- `ui/components/premium/premium_backdrop.gd`
- `ui/progression/progression_dashboard_view.gd`, `progression_screen.gd`
- `ui/statistics_screen.gd`
- `services/online/online_service.gd`
- `services/app_state.gd`: Android Geri tuşunun tek basışta iki seviye geri gitmesi düzeltildi (OS-32 §8).
- `i18n/en.po`, `i18n/tr.po`
- Testler: `tests/os05_profile.gd`, `os06_ui.gd` (Geri tekilleştirmesi), `os07_settings.gd`, `os09_ui.gd`, `os12_ui.gd`, `ui_redesign.gd`, `smoke.gd`, `run.sh`

## 16. Duyarlı Yerleşim

- Her sayfada tek dikey `ScrollContainer` var; başlık kaydırılan alanın dışında.
- Güvenli alan kenar boşluklarına ekleniyor (`_apply_safe_rect`).
- Tabletlerde içerik 1180 px genişlikte bir sütunda ortalanıyor.
- Test edilen boyutlar: 360×640, 360×800, 390×844, 393×852, 412×915, 430×932 ve tablet 820×1180, EN ve TR, hub/oyun/hesap sayfaları.
  - Hiçbir satır taşmıyor ya da kırpılmıyor.
  - Dokunma hedefi en az 44 birim.
  - Geri tuşu güvenli alanın içinde.
- Küçük ekran görüntüsü: `artifacts/os31/settings_small_screen.png`.

## 17. Yerelleştirme

- EN ve TR katalogları 124 anahtarla güncellendi; spec tablosundaki tüm çeviriler birebir uygulandı.
- Katalogda zaten eksik olan `ACTION_BACK`, `OS10_CANCEL`, `OS10_CLOUD_SYNC`, `OS10_DELETE_ACCOUNT` ve `OS10_CONFIRM_DELETE` de eklendi. Mevcut hesap ekranı da bunları kullanıyordu ve ham anahtar gösteriyordu.
- Test, ayar betiklerindeki her OS31/OS32 anahtarının iki dilde de çevrildiğini kontrol ediyor.

## 18. Test Sonuçları

Bkz. OS-32 raporu §Test Sonuçları (iki iş için ortak çalıştırma).

## 19. Görsel Karşılaştırma

- Önce: `artifacts/os31/settings_before.png`
- Sonra: `settings_after.png` (Oyun Ayarları), `settings_hub_after.png`
- Yan yana: `settings_comparison.png`
- Ayrıca: `settings_tr.png`, `settings_small_screen.png`, `settings_signed_out.png`, `settings_authenticated.png`, `settings_toggles_off.png`

Döngü 4 tur sürdü. Her turda gerçek Godot render'ı alındı ve referansla karşılaştırıldı:

1. İlk render: yapı doğru ama dişli küçük, ışınlar kartların arkasına kadar iniyordu.
2. Dişli büyütüldü (art scale 1.3), uzun başlıklar küçülerek sığdırıldı, gereksiz alt yazılar kaldırıldı.
3. Başlık çevresinde toplanan ışınlar için `settings` arka plan varyantı eklendi; dişliye 9 katmanlı derinlik verildi.
4. Satır ve bölüm yazıları spec aralığında küçültüldü; ayraçlar küçük ekranda kaybolmayacak kalınlığa getirildi.

Benzerlik yüzdesi verilmiyor.

## 20. Kalan Farklar

- **Satır yüksekliği:** referansta satırlar ≈ 32 birim, burada en az 44 birim (spec ve dokunma hedefi gereği). Bu yüzden içerik ekrana daha uzun yayılıyor.
- **Eksik satırlar:** referanstaki "Show Timer", "Show Score" ve "Difficulty/Normal" satırları yok (§7). Yerlerinde Tur Süresi ve gerçek oynanış ayarları var.
- **Gruplama:** OS-32 mimarisi gereği Hesap ve Destek bölümleri Oyun Ayarları'nda değil, Ayarlar hub'ında.
- **Görsel Efektler:** referanstaki gibi anahtar değil, değer satırı; gerçek model 3 kademeli.
- **Dişli çizimi:** SVG olduğu için referanstaki render kalitesine ve metalik yansımalara ulaşmıyor.

## 21. Bilinen Sınırlamalar

- Destek, gizlilik ve koşul adresleri tanımlı değil (yayın engelleyici, §10).
- Build numarası uygulama içinde gösterilmiyor.
- `adaptive_practice` zaten yalnızca oturum boyunca tutulan bir ayardı; bu değişmedi.
- iOS cihazda test edilmedi (NOT RUN). Android'de (Galaxy A53) Ayarlar ve Oyun Ayarları çalıştırıldı; ayrıntılar OS-32 raporu §8'de.
