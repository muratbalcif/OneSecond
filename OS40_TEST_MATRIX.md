# OS-40 — Test Matrisi

Tarih: 2026-12-06. Yalnız gerçekten çalıştırılan sonuçlar yazıldı.

## Sunucu

| Paket | Komut | Sonuç |
|---|---|---|
| Birim (tümü, 11'i OS-40) | `cd backend && npm test` | **82/82** |
| e2e (gerçek PostgreSQL 18, oturum saat dilimi +03, izole cluster) | `node --test test/os40-notifications.e2e.cjs` + `DATABASE_URL` | **10/10** |
| Migration iki kez `migrate deploy` | e2e betiği | İlk uygulama OK, ikincisi "No pending migrations" |
| Nest DI açılışı (`createApi` + `app.init`, bayraklar ve worker açık, Firebase kimliği yok) | geçici betik | Tüm servisler çözüldü; bir `tick` hatasız çalıştı |

e2e alt testleri:

1. Hesap değişimi: eski oyuncunun kuyruktaki mesajı yeni hesabın cihazına gitmez; token tek satırda kalır.
2. Oyuncu diline göre render ve sürümlü derin bağlantı payload'ı.
3. Geçici FCM hatası → backoff ile retry; ölü token temizliği; `DEAD`.
4. İki eşzamanlı worker → günlük engagement sınırı atomik (tam 2 gönderim).
5. Sessiz saat ertelemesi, DB oturum saat diliminden bağımsız (regresyon testi).
6. Kategori bayrağı ve tercihler gönderim anında yeniden kontrol edilir.
7. Elde tutma: döngü başına bir aşama; dönüşte iptal.
8. Gelen kutusu: kararlı cursor, okundu/açıldı/sil, sahiplik (404).
9. Kampanya: yalnız opt-in kitle, onay adı, duraklat/iptal.
10. Yük testi.

### Yük testi (mock sağlayıcı, gerçek cihaz yok)

4 worker, `OS40_RUN_LOAD=1`:

| Oyuncu | Süre | Tekrar gönderim |
|---|---|---|
| 100 | 315 ms | 0 |
| 1.000 | 1.510 ms | 0 |
| 10.000 | 10.643 ms (≈940/sn) | 0 |

Laptop üzerinde, yerel PostgreSQL. Üretim kapasitesi iddiası değildir. FCM'nin kendi gecikmesi dahil değildir.

## İstemci (Godot 4.7.2, headless)

| Paket | Sonuç | Not |
|---|---|---|
| `os49` (OS-40 bildirimleri) | **18/18** | Katalog ↔ i18n, derin bağlantı izin listesi/ayrıştırma, bekleyen rota, tercih doğrulama, izin açıklama kuralları, devre dışı sağlayıcı, cihaz gövdesinde token olmaması, bölüm gruplama. |
| ui_redesign, os30, os31, os33–os36, os38–os48, matrix, feedback, sessions | Hepsi geçti | |
| smoke | 718 geçti / 7 kaldı, 104 "Lambda capture … freed" hatası | **OS-40 öncesiyle aynı.** HEAD'in temiz kopyasında da 718/7/104. |
| os37 | 58 / 3 kaldı | **OS-40 öncesinde de var.** Temiz HEAD'de aynı 3 hata. `AiBattleStore.VERSION` 2'ye çıkmış, test hâlâ 1 bekliyor; eşleştirme zaman aşımı görünümü. |
| reload | 2 / 1 kaldı ("duration, isolated record…") | **OS-40 öncesinde de var.** Temiz HEAD'de aynı. |

## Android release APK

| Kontrol | Sonuç |
|---|---|
| AAR derleme (`build_plugin.sh`) | BUILD SUCCESSFUL |
| `--export-release "Android"` | exit 0 |
| Manifest: `POST_NOTIFICATIONS`, servis, receiver, plugin meta-data, auto-init kapalı | Var |
| dex: plugin, messaging servisi, `FirebaseMessaging` | Var |

## YAPILMADI — cihaz testleri (sürüm öncesi zorunlu)

| # | Senaryo | Android | iOS |
|---|---|---|---|
| 1 | 3 oyun sonra açıklama penceresi; "Bildirimleri aç" → sistem diyaloğu bir kez | ☐ | Engelli |
| 2 | Reddet → tekrar sistem diyaloğu açılmaz; Ayarlar'da sistem ayarı kısayolu | ☐ | Engelli |
| 3 | Token kaydı (`/notifications/devices/register`), log'da token yok | ☐ | Engelli |
| 4 | Arka planda düello daveti → `duels` kanalı; dokununca DUEL_DETAIL | ☐ | Engelli |
| 5 | Uygulama kapalıyken dokunma (cold start) → doğru ekran | ☐ | Engelli |
| 6 | Ön planda mesaj → uygulama içi banner, sistem bildirimi yok | ☐ | Engelli |
| 7 | Oyun sırasında dokunma → rota oyun bitince uygulanır | ☐ | Engelli |
| 8 | Hesap değiştir / çıkış → eski hesabın bildirimi gelmez | ☐ | Engelli |
| 9 | Kanal kapatma (sistem ayarı) ve uygulama içi kategori kapatma | ☐ | Engelli |
| 10 | Misafir yerel hatırlatması; giriş sonrası iptal | ☐ | Engelli |
| 11 | TR/EN cihaz dili → kanal adları ve metinler | ☐ | Engelli |
| 12 | Gelen kutusu: rozet, okundu, tümünü okundu, sil | ☐ | ☐ (HTTP, iOS'ta da çalışmalı) |
