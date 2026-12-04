const { test } = require('node:test');
const assert = require('node:assert/strict');
const { FRIEND_LIMITS } = require('../dist/social/social-limits');
const { PresenceService } = require('../dist/social/presence.service');

test('friend limits match OS-22 policy', () => {
  assert.equal(FRIEND_LIMITS.maxFriends, 100);
  assert.equal(FRIEND_LIMITS.maxOutgoingPending, 20);
  assert.equal(FRIEND_LIMITS.maxDailyRequests, 30);
  assert.equal(FRIEND_LIMITS.declineCooldownHours, 24);
  assert.equal(FRIEND_LIMITS.presenceHeartbeatSec, 30);
  assert.equal(FRIEND_LIMITS.presenceTtlSec, 90);
});

test('presence heartbeat stores TTL and falls back when Redis is down', async () => {
  const store = new Map();
  const redis = {
    client: {
      async set(key, value, options) {
        store.set(key, { value, ex: options?.EX });
        return 'OK';
      },
      async get(key) {
        return store.get(key)?.value ?? null;
      },
      async mGet(keys) {
        return keys.map((key) => store.get(key)?.value ?? null);
      },
    },
  };
  const presence = new PresenceService(redis);
  const beat = await presence.heartbeat('player-a', 'ONLINE');
  assert.equal(beat.status, 'ONLINE');
  assert.equal(beat.ttl_sec, 90);
  assert.equal(store.get('os:presence:player-a').ex, 90);
  assert.equal(await presence.statusFor('player-a', true), 'ONLINE');
  assert.equal(await presence.statusFor('player-a', false), 'OFFLINE');

  const broken = new PresenceService({
    client: {
      async set() { throw new Error('down'); },
      async get() { throw new Error('down'); },
      async mGet() { throw new Error('down'); },
    },
  });
  assert.equal((await broken.heartbeat('player-b')).status, 'UNKNOWN');
  assert.equal(await broken.statusFor('player-b', true), 'UNKNOWN');
  const statuses = await broken.statuses(['a', 'b'], new Map([['a', true], ['b', true]]));
  assert.equal(statuses.get('a'), 'UNKNOWN');
});

test('presence batch respects privacy reveal map', async () => {
  const redis = {
    client: {
      async mGet() { return ['ONLINE', 'IN_GAME']; },
    },
  };
  const presence = new PresenceService(redis);
  const statuses = await presence.statuses(['a', 'b'], new Map([['a', true], ['b', false]]));
  assert.equal(statuses.get('a'), 'ONLINE');
  assert.equal(statuses.get('b'), 'OFFLINE');
});

test('LeaderboardService invalidateFriends bumps player-specific version', async () => {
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
  const service = new LeaderboardService({}, { require() {} }, redis);
  await service.invalidateFriends('player-1');
  assert.equal(versions.get('os:lb:ver:friends:player-1'), '1');
});
