# OS-40 — Sürüm Kontrol Listesi

## Kod ve test (bu çalışmada yapıldı)

- [x] Backend birim testleri 82/82.
- [x] e2e (PostgreSQL) 10/10; migration iki kez deploy.
- [x] Mock sağlayıcıyla yük testi: 100 / 1k / 10k oyuncu, tekrar yok.
- [x] Nest DI açılışı ve worker tick.
- [x] Godot `os49` 18/18; diğer suite'ler OS-40 öncesiyle aynı (bkz. `OS40_TEST_MATRIX.md`).
- [x] Android AAR + release APK: manifest ve dex doğrulandı.
- [x] EN/TR metinler (65 `NOTIF_*` anahtarı); spec'in izin metinleri birebir.

## Sürüm öncesi (yapılmadı)

- [ ] **Android cihaz testi:** `OS40_TEST_MATRIX.md` 1–12.
- [ ] Firebase Console: FCM v1 açık, servis hesabı izni (`OS40_FIREBASE_SETUP.md`).
- [ ] Paket adı kararı: spec `com.mzglabs.onesecond` diyor; uygulama `com.mzglabs.reflexrush`. Değişiklik yapılmadı.
- [ ] Play Console:
  - Data safety formunda "Device or other IDs" (FCM token) beyan edilmeli.
  - Android 13 hedefinde `POST_NOTIFICATIONS` için ek beyan gerekmez.
- [ ] Gizlilik politikası: push token ve bildirim etkileşim verisi (90/30 gün saklama).
- [ ] Production `.env` OS-40 satırları eklendi (hepsi `false`).
- [ ] Migration öncesi yedek alındı (`deploy.sh` alır).
- [ ] Kademeli açma planı ve sorumlu (`OS40_DEPLOYMENT_RUNBOOK.md`).

## iOS

- [ ] APNs köprüsü yazılmadı: **iOS'ta push bu sürümde yok.** Mağaza açıklamasında iOS push vaadi olmamalı.

## Yayından sonra (ilk 7 gün)

- [ ] `PushOutbox` durum dağılımı; `DEAD` ve `BLOCKED` sıfıra yakın.
- [ ] `UNREGISTERED` oranı (ölü token) makul.
- [ ] Engagement bütçesi aşılmıyor: oyuncu başına günde ≤ 2.
- [ ] Açılma oranı `metrics` ile izleniyor.
- [ ] Destek kanalında "çok bildirim" şikâyeti yok.
