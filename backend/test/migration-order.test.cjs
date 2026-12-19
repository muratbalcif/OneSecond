const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const migrationsDir = path.join(__dirname, '..', 'prisma', 'migrations');

test('canonical migration order matches production purchase_grant timestamp', () => {
  const entries = fs.readdirSync(migrationsDir)
    .filter((name) => fs.statSync(path.join(migrationsDir, name)).isDirectory())
    .sort();
  assert.deepEqual(entries, [
    '20261130090000_online_foundation',
    '20261130091000_competition_rewards',
    '20261130110000_cosmetics_economy',
    '20261130120000_monetization_foundation',
    '20261130130000_purchase_grant_products',
    '20261204100000_leaderboard_score_index',
    '20261204120000_ranked_rating',
    '20261204140000_ranked_event_kind',
    '20261204160000_online_daily_os21',
    '20261204180000_friends_os22',
    '20261204190000_duels_os23',
    '20261204200000_seasons_os24',
    '20261204210000_os25_push_indexes',
    '20261204220000_bots_os_bot01',
    '20261204230000_username_auth_os28',
    '20261205100000_matchmaking_os37',
    '20261206120000_os40_notifications',
    '20261207120000_os43_admin',
    '20261208120000_os44_player_identity',
    '20261209120000_os43f_liveops',
    '20261210120000_os43g_analytics_integrity',
    '20261211120000_os43e1_liveops_ads_notifications',
    '20261212120000_os43_minigame_config_sync',
    '20261213120000_match_setup_rules',
    '20261214120000_bundle_discount',
    '20261215120000_os45_support_center',
    '20261216120000_os51_referrals',
    '20261220120000_os46_rotation_telemetry',
  ]);
  assert.ok(!entries.includes('20260304080000_purchase_grant_products'));
  const purchase = fs.readFileSync(
    path.join(migrationsDir, '20261130130000_purchase_grant_products', 'migration.sql'),
    'utf8',
  );
  assert.match(purchase, /StoreProduct/);
  assert.match(purchase, /onesecond_remove_ads/);
});
