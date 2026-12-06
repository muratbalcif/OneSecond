# OS-40 — Elde Tutma ve Sıklık Politikası

## Anlamlı etkinlik

İstemci yalnız şu durumlarda `POST /notifications/activity` gönderir:

- Uygulamanın ön plana gelmesi (`foreground`; istemcide 10 dakika throttle uygulanır).
- Tamamlanan oyun (`game_completed`).

Sunucu tarafındaki `challenge|ranked|duel` türleri de kabul edilir. Arka plan yoklaması, token yenileme ve heartbeat **etkinlik sayılmaz**: `/devices` kaydı `lastActiveAt` alanına dokunmaz.

## Aşamalar

`NOTIFICATION_RETENTION_DAYS=2,5,10,30`

| Hareketsizlik | Tip | Hedef |
|---|---|---|
| 2 gün | RETENTION_DAY_2 | HOME |
| 5 gün | RETENTION_DAY_5 | DAILY_CHALLENGE |
| 10 gün | RETENTION_DAY_10 | HOME |
| 30 gün | RETENTION_DAY_30 (son) | HOME |

- Bir hareketsizlik döngüsünde her aşama en fazla **bir kez** gönderilir. Döngünün kimliği `lastActiveAt` değeridir. Dedupe anahtarı `retention:<lastActiveAt ms>:<aşama>` biçimindedir.
- Aşama ilerletme koşullu bir güncellemedir: `retentionStage < aşama AND lastActiveAt = okunan`. Birden çok worker aynı aşamayı iki kez kuyruğa koyamaz.
- Uzun süre yok olan bir oyuncu yalnız en yüksek vadesi gelmiş aşamayı alır. Örneğin 40 gündür gelmeyen oyuncuya yalnız day 30 gider; 2/5/10 geriye dönük gönderilmez.
- Day 30'dan sonra hiçbir şey gönderilmez.
- Oyuncu döndüğünde:
  - `lastActiveAt` güncellenir ve aşama 0'a döner; yeni döngü başlar.
  - Bekleyen `RETENTION_*` satırları `CANCELLED (PLAYER_RETURNED)` olur.
  - Gönderim anında da yeniden kontrol yapılır: kuyruğa alındıktan sonra etkinlik varsa satır `SKIPPED (NOT_ELIGIBLE)` olur.
- Kişiselleştirme yalnız gerçek veriyle yapılır. Şablonlarda kişisel alan yoktur; hedef ekran gerçek içeriği gösterir.

## Zamanlanmış hatırlatmalar (oyuncunun yerel saati)

Oyuncunun IANA saat dilimi cihaz kaydından, etkinlikten ya da tercihlerden gelir. Geçersizse UTC kullanılır.

| Yerel saat | Tip | Koşul |
|---|---|---|
| 09:30 | DAILY_REWARD_AVAILABLE veya DAILY_CHALLENGE_AVAILABLE | Bkz. katalog |
| 18:00 | DAILY_CHALLENGE_INCOMPLETE | Seri yok, son 14 günde oynamış, bugün bitmemiş |
| 20:00 | DAILY_CHALLENGE_INCOMPLETE (seri koruma) | Seri ≥ 1, bugün bitmemiş. Dedupe anahtarı 18:00 ile aynıdır, günde tek gönderim olur. |
| Pazartesi 18:00 | WEEKLY_CHALLENGE_AVAILABLE | Son 14 günde rekabetçi skor |
| Pazar 18:00 | WEEKLY_CHALLENGE_EXPIRING | İlerleme var, hedefler tamamlanmamış |
| Sezon bitişi −24 saat | SEASON_ENDING | Mevcut sezon servisi |
| Düello bitişi −2 saat | DUEL_EXPIRING | Davetliye |

- Her oyuncunun yerel günü bir kez planlanır (`lastScheduledDate`).
- Satırlar slot anına `availableAt` ile yazılır. Uygunluk gönderimden hemen önce tekrar kontrol edilir.
- Bilinen sınır: aynı gün içinde bir DST geçişi olursa slot en fazla 1 saat kayabilir (yılda iki kez). Kodda `shortcut:` yorumuyla işaretli.

## Sıklık ve sessiz saatler

Değerler varsayılandır; ortam değişkeniyle ayarlanır.

| Kural | Değer | Uygulama |
|---|---|---|
| Sessiz saatler | 22:00–09:00 yerel | Engagement mesajlar her zaman ertelenir. İşlemsel mesajlar oyuncu sessiz saati açık tuttuysa ertelenir. Ertelenen satır pencere bitince gönderilir; TTL dolarsa `EXPIRED` olur. |
| Günlük en fazla engagement | 2 (yerel takvim günü) | Aşılırsa `SKIPPED (DAILY_CAP)` |
| Haftalık en fazla engagement | 5 (kayan 7 gün) | Aşılırsa `SKIPPED (WEEKLY_CAP)` |
| İki engagement arası en az | 6 saat | `DEFER (MIN_INTERVAL)` |
| Atomiklik | `PlayerEngagementState … FOR UPDATE` ve aynı transaction'da `sentAt` rezervi | Başarısız gönderimde rezerv geri alınır. e2e testinde iki worker eşzamanlı çalışır; sonuç tam 2 gönderimdir. |

İşlemsel mesajlar (arkadaş, düello, rank, sezon ödülü) engagement bütçesinden **düşmez**.

## Oyuncu kontrolü

- Ana anahtar kapalıysa hiçbir push gitmez.
- Kategori anahtarı kapalıysa o kategori gitmez (`CATEGORY_DISABLED`).
- Duyurular (promosyon) **varsayılan kapalıdır**; oyuncu açarsa gelir.
- Oyuncu sessiz saatleri açıp kapatabilir, başlangıç ve bitişini değiştirebilir.
- İşletim sistemi izni reddedilmişse:
  - Cihaz kaydı `permission=denied` olur, token silinir.
  - İşletim sistemi diyaloğu tekrar açılmaz. Ayarlar sayfası sistem ayarlarına kısayol gösterir.

## Saklama süreleri

| Veri | Süre |
|---|---|
| Gelen kutusu ve sonuçlanmış outbox satırları | 90 gün (`NOTIFICATION_HISTORY_RETENTION_DAYS`) |
| Teslim olayları | 30 gün (`NOTIFICATION_DELIVERY_LOG_RETENTION_DAYS`) |

Temizlik worker içinde saatte bir çalışır, yalnız `NOTIFICATION_WORKER_ENABLED=true` iken.
