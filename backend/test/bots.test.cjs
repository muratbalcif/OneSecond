const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  BOT_USERNAMES, BOT_SKILL_QUOTA,
} = require('../dist/bots/bot-names');
const {
  clampScore, sampleScore, sampleRating, rngFromSeed, periodKeys, partitionsForModes, skillBand,
} = require('../dist/bots/bot-scoring');

test('bot username pool is exactly 100 unique names', () => {
  assert.equal(BOT_USERNAMES.length, 100);
  assert.equal(new Set(BOT_USERNAMES).size, 100);
});

test('skill quota sums to 100', () => {
  const total = Object.values(BOT_SKILL_QUOTA).reduce((sum, value) => sum + value, 0);
  assert.equal(total, 100);
});

test('score clamps respect catalog mode caps', () => {
  assert.equal(clampScore(99, 'ranked'), 10);
  assert.equal(clampScore(99, 'daily'), 10);
  assert.equal(clampScore(999, 'classic'), 500);
  assert.equal(clampScore(-3, 'classic'), 0);
});

test('sampleScore stays inside skill bands for classic', () => {
  const rng = rngFromSeed('unit-classic');
  for (let i = 0; i < 40; i += 1) {
    const score = sampleScore({
      skill: 'INTERMEDIATE',
      modeId: 'classic',
      durationMs: 3000,
      multiplier: 1,
      rng,
    });
    assert.ok(score >= 0 && score <= 500);
  }
});

test('sampleRating stays non-negative', () => {
  const rng = rngFromSeed('unit-rp');
  const rating = sampleRating('ELITE', 1.1, rng);
  assert.ok(rating >= skillBand('ELITE').rpMin * 0.8);
  assert.ok(rating <= skillBand('ELITE').rpMax * 1.2);
});

test('period keys expose daily/weekly/all_time', () => {
  const periods = periodKeys(new Date('2026-12-04T12:00:00Z'));
  assert.equal(periods.allTime.kind, 'all_time');
  assert.equal(periods.daily.key, '2026-12-04');
  assert.equal(periods.weekly.kind, 'weekly');
});

test('partitions cover classic/survival durations and extreme', () => {
  const parts = partitionsForModes();
  assert.equal(parts.filter((p) => p.mode_id === 'classic').length, 5);
  assert.equal(parts.filter((p) => p.mode_id === 'survival').length, 5);
  assert.equal(parts.filter((p) => p.mode_id === 'extreme').length, 1);
});

test('visibleBotCount shrinks as real players grow', () => {
  const { BotsService } = require('../dist/bots/bots.service');
  const config = {
    botLeaderboardTargetSize: 100,
    enabled(flag) {
      return [
        'FEATURE_BOT_PLAYERS',
        'FEATURE_BOT_LEADERBOARDS',
        'FEATURE_BOT_AUTO_REDUCTION',
      ].includes(flag);
    },
  };
  const service = new BotsService({}, config, {});
  assert.equal(service.visibleBotCount(0), 100);
  assert.equal(service.visibleBotCount(25), 75);
  assert.equal(service.visibleBotCount(50), 50);
  assert.equal(service.visibleBotCount(75), 25);
  assert.equal(service.visibleBotCount(100), 0);
  assert.equal(service.visibleBotCount(140), 0);
});

test('visibleBotCount is zero when leaderboard bots disabled', () => {
  const { BotsService } = require('../dist/bots/bots.service');
  const config = {
    botLeaderboardTargetSize: 100,
    enabled() { return false; },
  };
  const service = new BotsService({}, config, {});
  assert.equal(service.visibleBotCount(0), 0);
});

test('mergeEntries ranks reals ahead of equal-score bots by public_code and marks is_bot', () => {
  const { LeaderboardService } = require('../dist/leaderboards/leaderboards.service');
  const bots = { async version() { return '0'; }, visibleBotCount() { return 2; } };
  const service = new LeaderboardService({}, { require() {}, enabled() { return true; } }, {
    client: { async get() { return null; }, async set() { return 'OK'; }, async incr() { return 1; } },
  }, bots);
  const merged = service.mergeEntries(
    [{ public_code: 'aaa', display_name: 'Real', avatar_id: 'avatar_default', country: 'US', level: 2, score: 50, is_bot: false }],
    [
      { public_code: 'bbb', display_name: 'BotA', avatar_id: 'avatar_neon', country: 'TR', level: 1, score: 80, is_bot: true },
      { public_code: 'ccc', display_name: 'BotB', avatar_id: 'avatar_cat', country: 'DE', level: 1, score: 50, is_bot: true },
    ],
  );
  assert.equal(merged.entries[0].display_name, 'BotA');
  assert.equal(merged.entries[0].is_bot, true);
  assert.equal(merged.entries[1].display_name, 'Real');
  assert.equal(merged.entries[1].is_bot, false);
  assert.equal(merged.entries[2].is_bot, true);
  assert.equal(merged.entries[0].rank, 1);
});
