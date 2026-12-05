# OS-32 — Ayarlar Hub'ı ve Hesap & Güvenlik: Uygulama Raporu

OS-31 ile birlikte uygulandı. Ortak bileşenler ve Oyun Ayarları sayfası `OS31_IMPLEMENTATION_REPORT.md` dosyasında. Commit atılmadı, production'a dağıtım yapılmadı, production gizli anahtarlarına dokunulmadı.

## 1. Değişen Dosyalar

**Yeni:**
- `ui/settings/settings_screen.gd`: tüm sayfalar tek sahnede (`page` ile seçiliyor).
- `ui/settings/settings_row.gd`, `settings_section.gd`, `settings_hero_card.gd`, `settings_dialog.gd`, `secure_password_field.gd`
- `ui/components/premium/premium_toggle.gd`
- `assets/settings/` (47 SVG + LICENSE.md)
- `tests/os31_settings.gd`, `tests/os31_capture.gd/.tscn`

**Değişen:**
- `scenes/settings.tscn`
- `services/scene_router.gd`: `settings(page := &"hub")`
- `services/online/online_service.gd`:
  - `last_sync_unix` eklendi.
  - Senkronizasyon sürerken `run_cloud_sync()` ikinci isteği başlatmıyor.
- `services/app_state.gd`: Android Geri tuşu çift istek düzeltmesi (§8).
- `ui/safe_screen.gd`, `ui/menu_screen.gd`, `ui/progression/*`, `ui/statistics_screen.gd`
- `ui/design_system/arena_premium_theme.gd`, `ui/components/premium/premium_backdrop.gd`
- `i18n/en.po`, `i18n/tr.po`
- Testler: `os05_profile`, `os06_ui`, `os07_settings`, `os09_ui`, `os12_ui`, `ui_redesign`, `smoke`, `run.sh`

## 2. Ekran Yapısı

- **Ayarlar (hub):**
  - Oyun Ayarları kartı ve Hesap & Güvenlik kartı (gerçek hesap özeti ile).
  - **Tercihler:** Dil, Bildirimler.
  - **Satın Alımlar:** Satın Alımları Geri Yükle.
  - **Destek:** Yardım & SSS, Bize Ulaşın, Gizlilik & Koşullar, Gizlilik Seçenekleri, Hakkında.
- **Oyun Ayarları:** ayrı sayfa (OS-31 raporu §7).
- **Hesap & Güvenlik** (alt menü yok):
  - **Hesap:** Kullanıcı adı salt okunur. Görünen ad düzenlenebilir. E-posta satırı yalnızca doğrulanmış bir kurtarma e-postası varsa çıkıyor.
  - **Güvenlik:** Şifre Değiştir, Kurtarma Kodu, Oturum Yönetimi. Yalnızca kullanıcı adı/şifre hesaplarında görünüyor.
  - **Veri & Senkron:** Cloud Sync (gerçek durum), Verilerimi İndir, Hesabı Sil.
  - **Çıkış Yap:** onay penceresiyle.
  - **Misafir durumu:** açıklama, "Hesap Oluştur" (OS-28 yükseltme/kayıt) ve "Giriş Yap". Çevrim içi hizmet kapalıysa ikisi de devre dışı.
- **Alt sayfalar:** Şifre Değiştir, Kurtarma Kodu, Oturumlar, Cloud Sync, Veri İndirme, Hesap Silme, Bildirimler, Yardım, Hakkında, Gizlilik.
- **Geri davranışı** (her biri tek seviye, cihazda doğrulandı):
  - Açık bir diyalog varsa önce o kapanıyor.
  - Hesap alt sayfaları → Hesap.
  - Diğer sayfalar → hub.
  - Hub → Profil.

## 3. Yeniden Kullanılan Bileşenler

- OS-30 premium sistemi: `GradientCard`, `PremiumSurface`, `NeonButton`, `IllustratedIcon`, `PremiumBackdrop`, `ArenaPremiumTheme`.
- `ProgressionDashboardView.header()`, `DurationSelector`, `VolumeSettingRow`, `ButtonFeedback`.
- OS-28 hesap akışları: auth ekranı (giriş, kayıt, yükseltme) ve kurtarma uyarı metinleri (`OS28_*`).
- Mevcut `OnlineService` API'leri. Yeni bir HTTP istemcisi ya da servis yazılmadı.

## 4. Görseller

- `assets/settings/shield_hero.svg` (kilitli kalkan) ve hesap ikonları: kilit, anahtar, cihazlar, indir, çöp, çıkış, zil, göz, kopyala, senkron.
- Hepsi özgün SVG; lisans `assets/settings/LICENSE.md`.
- Emoji yok. Referans görsel doku olarak kullanılmadı.

## 5. Backend Entegrasyonu

| Özellik | Çağrı | Not |
|---|---|---|
| Görünen ad | `PATCH /players/me` | Yerelde de backend kuralıyla doğrulanıyor: en fazla 24 karakter, `^[\p{L}\p{M}\p{N} ._'’-]+$` |
| Şifre değiştir | `OnlineService.change_password` | Mevcut şifre gerekli. Yeni şifre kuralları istemcide de kontrol ediliyor. |
| Kurtarma kodu | `OnlineService.regenerate_recovery_code` | Şifre ve onay gerekli. Eski kod geçersiz oluyor. |
| Tüm cihazlardan çıkış | `OnlineService.logout_all_devices` | Şifre ve onay gerekli. |
| Cloud Sync | `OnlineService.run_cloud_sync` | Tercihler ve yerel istatistikler senkronize ediliyor. Cüzdan ve haklar sunucunun yetkisinde, yazılmıyor. |
| Verilerimi indir | `POST /players/me/export` | JSON görüntüleyici ve kopyala. Kimlik bilgisi tablosu dışa aktarılmıyor (backend tarafında). |
| Hesap silme | `DELETE /players/me` | Başarılı olunca yerel hesap önbelleği temizleniyor ve oturum kapatılıyor. |
| Bildirimler | `push_preferences` / `update_push_preferences` | Yalnızca sunucunun döndürdüğü kategoriler gösteriliyor. Kayıt başarısız olursa anahtar eski haline dönüyor. |
| Geri yükleme | `MonetizationService.restore_store_purchases` | Tek seferlik `restore_completed` bağlantısı ve 20 sn zaman aşımı. |
| Gizlilik seçenekleri | `MonetizationService.show_privacy_options` | UMP sağlayıcısı yoksa satır devre dışı. |

Tüm istekler oturum sayacıyla (`_generation`) korunuyor: kullanıcı sayfadan çıkınca geç gelen cevap ekrana yazılmıyor. Uzun işlemlerde `_busy` aynı işlemin iki kez tetiklenmesini engelliyor.

## 6. Desteklenen ve Desteklenmeyen Özellikler

**Desteklenen:** görünen ad, şifre değiştirme, kurtarma kodu yenileme (tek gösterim), tüm cihazlardan çıkış, Cloud Sync (gerçek durum ve Şimdi Senkronize Et), veri indirme, hesap silme (onaylı), çıkış, misafir yükseltme, bildirim tercihleri, satın alma geri yükleme, gizlilik seçenekleri.

**Desteklenmeyen** (uydurulmadı, nedenleriyle gösteriliyor ya da hiç gösterilmiyor):
- **İki Adımlı Doğrulama:** backend'de yok, satır eklenmedi.
- **Aktif oturum listesi:** backend listeleme endpoint'i sunmuyor. Oturumlar sayfası bunu açıkça yazıyor ve yalnızca "Tüm cihazlardan çıkış" sunuyor.
- **E-posta:** yalnızca doğrulanmış kurtarma e-postası varsa gösteriliyor; değiştirme akışı yok.
- **Push bildirimi teslimi:** istemci henüz FCM token kaydetmiyor. Bildirimler sayfası tercihlerin kaydedildiğini ama teslimin bu sürümde aktif olmadığını söylüyor. Ayrıca işletim sistemi bildirim izni istenmiyor.
- **Silmeden önce yeniden kimlik doğrulama:** backend `DELETE /players/me` yakın zamanda giriş yapılmış olmasını şart koşmuyor. İstemcide şunlar var: "Anladım" anahtarı → Hesabı Sil → onay penceresi.
- **Destek, gizlilik ve koşul adresleri:** proje ayarlarında tanımlı değil, satırlar "Ayarlanmadı" gösteriyor. **Yayın engelleyici.**
- **Build numarası:** çalışma anında okunamıyor, yalnızca sürüm gösteriliyor.
- **iOS geri yükleme:** sağlayıcı yolu cihazda doğrulanmadı.

## 7. Güvenlik Doğrulaması

- **Şifre alanları:** `secret`, şifre klavyesi, alan başına göster/gizle düğmesi. İşlemden sonra temizleniyor, hiçbir yerde saklanmıyor ya da loglanmıyor.
- **Kurtarma kodu:**
  - Yalnızca yenileme sonrasında bir kez gösteriliyor. `_pending_code` ilk çizimde okunup siliniyor; sayfadan çıkınca kod kayboluyor.
  - Etiketin otomatik çevirisi kapalı, yani kod çeviri sistemine de girmiyor.
  - Logda, analitikte ve dokümantasyon ekran görüntülerinde yok. `recovery_code.png` yalnızca yenileme formunu gösteriyor.
- **Token'lar:** Firebase/oturum token'ları, satın alma token'ları ve iç kimlik bilgileri hiçbir ekranda gösterilmiyor. Veri dışa aktarımı backend'in güvenli projeksiyonunu kullanıyor.
- **Ekran görüntüleri:** yalnızca test fikstürü kullanıldı (`reflex_ace` / "Reflex Ace", uydurma). Karşılaştırma görselindeki referans ekrandaki gerçek kullanıcı adı ve e-posta karartıldı.
- **Yıkıcı işlemler:** hepsi onay istiyor (çıkış, tüm cihazlardan çıkış, kod yenileme, hesap silme). Hesap silme için ayrıca "Anladım" anahtarı gerekiyor.
- **Testli:** kurtarma kodu tek gösterim, şifre alanlarının gizliliği, işlemlerin iki kez tetiklenmemesi, silme akışı, misafir ve anonim durumlar.

## 8. Testler

**Komut:** `./tests/run.sh` (`set -eu` nedeniyle bilinen ilk hatada durduğu için satırlar tek tek de çalıştırıldı).

- **os31 (yeni):** 71 PASS, 0 FAIL. Kapsam: görseller, yerelleştirme, kurallar, 13 sayfa, anahtarlar, seçiciler, dil, hesap durumları, geri yükleme, bağlantılar, yerleşim (7 boyut, EN/TR), temizlik, yönlendirme, Android Geri.
- **Yeşil:** os05/06/07/09/12 UI, ui_redesign, os28, os29, os30, matrix, feedback, sessions ve tüm os11/os12/os14–16/os20_1/os22–27 satırları.
- **Bilinen, bu işten önce de var olan hatalar** (dokunulmadı):
  - smoke: 7 FAIL (game over / Survival / restart zinciri)
  - reload: 3 FAIL
  - os09_daily: 1 FAIL
  - os17_purchases: kaynak sızıntısı uyarısı
  - os19, os20, os21: derleme hatası (`SaveService` / `SceneRouter` tanınmıyor)

**Cihazda bulunan ve düzeltilen hata:**
- **Belirti:** Galaxy A53'te Oyun Ayarları'nda Android Geri tuşu bir seviye atlayıp doğrudan Profil'e dönüyordu.
- **Neden:** Logcat'te tek bir basışın iki `GO_BACK_REQUEST` ürettiği görüldü (art arda iki kare, yaklaşık 66 ms arayla). Edit Profile'da sayfa değişimi ertelendiği için bu hata görünmüyordu.
- **Düzeltme:** `AppState` içinde, artan saatle (`Time.get_ticks_msec`) 250 ms'lik tekilleştirme.
- **Test:** os31'e test eklendi. os06'daki ardışık iki ayrı Geri senaryosu, tekilleştirmeyi sıfırlayacak şekilde güncellendi.
- **Doğrulama:** cihazda düzeltme sonrası Oyun Ayarları → Ayarlar → Profil (`artifacts/os32/device_android_back_navigation.png`).

**Cihaz testleri:**
- **Android, Galaxy A53 (RFCW10JVPQH): RUN.**
  - Debug APK yüklendi; Profil → Ayarlar → Oyun Ayarları açıldı.
  - Gerçek kayıtlı değerler göründü.
  - Müzik anahtarı açıldı/kapandı ve eski haline getirildi.
  - Geri tuşu doğrulandı.
  - Görseller: `artifacts/os32/device_android_settings.png`, `device_android_game_settings.png`.
  - Cihaz oturumu kapalıydı. Giriş yapılmış hesap akışları cihazda **çalıştırılmadı**; bunlar masaüstü render'ı ve testlerle doğrulandı.
- **iOS: NOT RUN** (cihaz yok).

## 9. Görsel Karşılaştırma

- `artifacts/os32/visual_comparison.png`: referans Oyun Ayarları | bizim render | referans Hesap & Güvenlik | bizim render.
- Diğer ekran görüntüleri (390×844, Godot render'ı): `settings.png`, `game_settings.png`, `account_security.png`, `account_guest.png`, `change_password.png`, `recovery_code.png`, `cloud_sync.png`, `session_management.png`, `delete_account_confirmation.png`, `settings_tr.png`, `account_security_tr.png`, `settings_tr_small_screen.png` (360×640), `notifications.png`, `help.png`, `about.png`.

**Benzer olanlar:** başlık + hero yerleşimi, kalkan/dişli çizimleri, renkli bölüm ikonları, tek panelli bölümler, ince ayraçlar, durum çipi ("Synced"), kırmızı silme satırı, çerçeveli Çıkış butonu.

**Farklar:**
- Satırlar referanstan daha yüksek (44 birim dokunma hedefi).
- 2FA ve "2 cihaz" satırları yok (backend desteklemiyor).
- E-posta satırı yalnızca doğrulanmış e-postada görünüyor.
- Şifre Değiştir, Hesap bölümünde değil Güvenlik bölümünde.

Benzerlik yüzdesi verilmiyor.

## 10. Engeller ve Açık Konular

1. **Yayın engelleyici:** `application/config/support_url` ve `privacy_policy_url` (isteğe bağlı olarak `terms_url`) `project.godot` içine eklenmeli.
2. Push teslimi için FCM token kaydı yok. Bildirim tercihleri kaydediliyor ama teslim edilmiyor.
3. Backend'de oturum listesi, 2FA ve silme için yakın zamanda giriş şartı yok. İstemci bunları desteklemiyor olarak gösteriyor.
4. iOS cihaz testi ve iOS geri yükleme akışı yapılmadı.
5. Giriş yapılmış hesap akışları Android cihazda denenmedi (cihazda hesap yok; fikstür kullanılmadı).
