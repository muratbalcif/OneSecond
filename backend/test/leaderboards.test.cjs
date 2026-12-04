const { test } = require('node:test');
const assert = require('node:assert/strict');
const { levelFor } = require('../dist/leaderboards/leaderboards.service');

test('levelFor matches client progression thresholds', () => {
  assert.equal(levelFor(0), 1);
  assert.equal(levelFor(99), 1);
  assert.equal(levelFor(100), 2);
  assert.equal(levelFor(250), 3);
  assert.equal(levelFor(Number.NaN), 1);
  assert.equal(levelFor(-10), 1);
});

test('LeaderboardService cache invalidation bumps partition version', async () => {
  const { LeaderboardService } = require('../dist/leaderboards/leaderboards.service');
  const versions = new Map();
  const redis = {
    client: {
      async get(key) { return versions.get(key) ?? null; },
      async set() { return 'OK'; },
      async incr(key) {
        const next = Number(versions.get(key) ?? '0') + 1;
        versions.set(key, String(next));
        return next;
      },
    },
  };
  const bots = { async version() { return '0'; }, visibleBotCount() { return 0; } };
  const service = new LeaderboardService({}, { require() {}, enabled() { return false; } }, redis, bots);
  await service.invalidatePartition('classic:1000');
  assert.equal(versions.get('os:lb:ver:classic:1000'), '1');
  await service.invalidatePartition('classic:1000');
  assert.equal(versions.get('os:lb:ver:classic:1000'), '2');
});
