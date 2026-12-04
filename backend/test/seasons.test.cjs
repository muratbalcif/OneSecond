const { test } = require('node:test');
const assert = require('node:assert/strict');
const { softResetRp, rewardForLeague, SEASON_RESET, SEASON_REWARDS } = require('../dist/seasons/season-config');

test('soft reset uses floor(previous * 0.60)', () => {
  assert.equal(SEASON_RESET.factor, 0.6);
  assert.equal(softResetRp(500), 300);
  assert.equal(softResetRp(1500), 900);
  assert.equal(softResetRp(2500), 1500);
  assert.equal(softResetRp(3500), 2100);
  assert.equal(softResetRp(5000), 3000);
  assert.equal(softResetRp(0), 0);
  assert.equal(softResetRp(-10), 0);
});

test('season rewards are non-cumulative per final league', () => {
  assert.equal(SEASON_REWARDS.minVerifiedMatches, 10);
  const gold = rewardForLeague('gold', 'season_01');
  assert.equal(gold.sc, 500);
  assert.deepEqual(gold.cosmetics, ['season_01_gold_frame']);
  const legend = rewardForLeague('legend', 'season_02');
  assert.equal(legend.sc, 2500);
  // Config v1 reuses season_01 catalog rows until later season cosmetics are seeded.
  assert.ok(legend.cosmetics.every((id) => id.startsWith('season_01_')));
});
