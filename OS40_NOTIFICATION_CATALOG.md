# OS-40 — Bildirim Kataloğu

Kaynaklar:

- Sunucu şablonları: `backend/src/notifications/catalog.ts` (`version: 1`).
- İstemci metinleri: `i18n/*.po` içindeki `NOTIF_<TYPE>` anahtarları. Yerel hatırlatmalar ve uygulama içi gösterim bunları kullanır.
- Başlık her zaman `Reflex Rush`.

**Sınıf (bütçe) sütunu:**

- **E** = engagement. Günlük ve haftalık bütçeden düşer, 6 saat aralık kuralına uyar ve sessiz saatlere her zaman uyar.
- **T** = transactional (işlemsel). Bütçeden düşmez; sessiz saatlere oyuncu tercihi açıksa uyar.

| Tip | Kategori / kanal | Sınıf | Hedef | TTL | Push | Tetikleyen (gerçek veri) | EN | TR |
|---|---|---|---|---|---|---|---|---|
| FRIEND_REQUEST_RECEIVED | social | T | FRIEND_REQUESTS | 7 gün | ✓ | `SocialService` (eski kind `friend_request`) | New friend request! | Yeni arkadaşlık isteği! |
| FRIEND_REQUEST_ACCEPTED | social | T | FRIEND_PROFILE | 7 gün | ✓ | `friend_accepted` | You have a new friend! | Yeni bir arkadaşın var! |
| DUEL_INVITE_RECEIVED | duels | T | DUEL_DETAIL | 1 gün | ✓ | `DUEL_INVITED`, `DUEL_REMATCH_INVITED` | You've been challenged! | Sana meydan okudular! |
| DUEL_INVITE_ACCEPTED | duels | T | DUEL_DETAIL | 1 gün | ✓ | `DUEL_ACCEPTED` | Your duel is ready! | Düellon hazır! |
| DUEL_OPPONENT_COMPLETED | duels | T | DUEL_DETAIL | 1 gün | ✓ | `DUEL_OPPONENT_COMPLETED` | Your opponent has finished. Your turn! | Rakibin oyununu tamamladı. Sıra sende! |
| DUEL_RESULT_READY | duels | T | DUEL_RESULT | 3 gün | ✓ | `DUEL_COMPLETED` | Your duel result is ready! | Düello sonucun hazır! |
| DUEL_EXPIRING | duels | T | DUEL_DETAIL | 2 saat | ✓ | Zamanlayıcı: `INVITED` düellonun bitmesine ≤ 2 saat kala davetliye. Gönderimde düello hâlâ açık mı diye yeniden bakılır. | Your duel expires soon. | Düellonun süresi yakında doluyor. |
| DAILY_CHALLENGE_AVAILABLE | challenges | E | DAILY_CHALLENGE | 12 saat | ✓ | 09:30 yerel saat, aktif seri ≥ 1 ve ödül hatırlatması yoksa | A new daily challenge awaits! | Yeni günlük görev seni bekliyor! |
| DAILY_CHALLENGE_INCOMPLETE | challenges | E | DAILY_CHALLENGE | 5 saat | ✓ | 18:00 (seri yok, son 14 günde oynamış) veya 20:00 (seri koruma). Günlük görev bitmişse gönderilmez. | Ready for today's reflex challenge? | Bugünkü refleks görevine hazır mısın? |
| WEEKLY_CHALLENGE_AVAILABLE | challenges | E | WEEKLY_CHALLENGE | 1 gün | ✓ | Pazartesi 18:00, son 14 günde rekabetçi skoru olanlara | A new week, a new challenge! | Yeni hafta, yeni meydan okuma! |
| WEEKLY_CHALLENGE_EXPIRING | challenges | E | WEEKLY_CHALLENGE | 6 saat | ✓ | Pazar 18:00, haftalık hedeflerde ilerleme var ama tamamlanmamışsa | Your weekly challenge ends soon. | Haftalık görevin yakında sona eriyor. |
| DAILY_REWARD_AVAILABLE | rewards | E | REWARDS | 12 saat | ✓ | 09:30, günlük bonus bugün alınmamış ve daha önce en az bir kez alınmışsa (`FEATURE_ADMOB_SSV`) | Your daily reward is ready! | Günlük ödülün hazır! |
| REWARD_CLAIM_AVAILABLE | rewards | T | REWARDS | 3 gün | ✓ | Katalogda tanımlı; sunucuda bekleyen ödül kaydı olmadığı için **otomatik tetiklenmiyor** | You have an unclaimed reward. | Alınmayı bekleyen bir ödülün var. |
| SEASON_REWARD_AVAILABLE | seasons | T | SEASON_REWARDS | 7 gün | ✓ | `SEASON_REWARD_GRANTED` (sezon ödülü yazıldığında) | Your season rewards are ready! | Sezon ödüllerin hazır! |
| SEASON_STARTED | seasons | E | SEASON_OVERVIEW | 2 gün | ✓ | `SeasonsService.notifySeasonStarted` | A new season has started! | Yeni sezon başladı! |
| SEASON_ENDING | seasons | E | SEASON_OVERVIEW | 12 saat | ✓ | Bitişe 24 saat kala (`notifySeasonEndingSoon`) | The season ends soon! | Sezon yakında sona eriyor! |
| RANK_PROMOTION | seasons | T | RANKED_DASHBOARD | 2 gün | ✓ | `RankedRatingService.applyAcceptedMatch`, daha üst lige çıkınca. Sezon başına her lig için bir kez. | Congratulations! You reached {league}. | Tebrikler! {league} ligine yükseldin. |
| ACHIEVEMENT_UNLOCKED | achievements | T | ACHIEVEMENTS | 1 gün | ✗ | Oyun sırasında uygulama içinde gösterilir; push yok | New achievement unlocked! | Yeni başarımın kilidi açıldı! |
| PERSONAL_RECORD_BROKEN | achievements | T | HOME | 1 gün | ✗ | Sonuç ekranında gösterilir; push yok | New personal record! | Yeni kişisel rekor! |
| RETENTION_DAY_2 | reminders | E | HOME | 12 saat | ✓ | 2 gün etkinlik yok | Ready for another round? | Yeni bir tura hazır mısın? |
| RETENTION_DAY_5 | reminders | E | DAILY_CHALLENGE | 12 saat | ✓ | 5 gün | Put your reflexes to the test again! | Reflekslerini yeniden test et! |
| RETENTION_DAY_10 | reminders | E | HOME | 12 saat | ✓ | 10 gün | Your next challenge is waiting. | Yeni meydan okuman seni bekliyor. |
| RETENTION_DAY_30 | reminders | E | HOME | 12 saat | ✓ | 30 gün (son aşama) | Ready to rediscover Reflex Rush? | Reflex Rush'ı yeniden keşfetmeye hazır mısın? |
| CAMPAIGN_ANNOUNCEMENT | announcements | E | kampanya hedefi | 2 gün | ✓ | Admin kampanyası; yalnız `announcements` tercihini açanlara | {body} | {body} |

Yalnız gelen kutusuna düşen (push gönderilmeyen) eski kind'lar: `DUEL_DECLINED`, `SEASON_COMPLETED`.

Lig adları (`{league}`): Bronze/Bronz, Silver/Gümüş, Gold/Altın, Platinum/Platin, Diamond/Elmas, Master/Usta, Legend/Efsane.

## Kurallar

- Hiçbir metin uydurma etkinlik içermez. Bot hesaplar push almaz: cihazları yoktur. Bot düellolarındaki gerçek oyuncu kendi düellosunun sonucunu alır.
- Şablon değişirse `version` artırılır. Outbox satırı `templateVersion` alanını, gelen kutusu yanıtı `template_version` alanını taşır.
- Yeni bir tip eklemek için:
  1. `CATALOG` girdisini ekleyin.
  2. `i18n` içine `NOTIF_<TYPE>` (EN+TR) anahtarlarını ekleyin.
  3. Gerekirse `stillEligible` kontrolünü yazın.
  4. Testlerdeki `SPEC_TYPES` / `TYPES` listelerini güncelleyin.
