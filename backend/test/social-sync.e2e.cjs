const assert = require('node:assert/strict');
const { test } = require('node:test');
const { randomBytes } = require('node:crypto');
const { PrismaClient } = require('@prisma/client');
const { SocialService } = require('../dist/social/social.service');
const { PresenceService } = require('../dist/social/presence.service');
const { CloudSyncService } = require('../dist/cloud-sync/cloud-sync.service');
const { CompetitionService } = require('../dist/competitive-runs/competition.service');

const url = process.env.OS10_TEST_DATABASE_URL;
const config = { require() {}, ticketSigningKey: Buffer.from('local-e2e-key-at-least-32-bytes-long') };
const redisStub = {
  async rate() {},
  client: {
    async incr() { return 1; },
    async expire() { return 1; },
    async set() { return 'OK'; },
    async get() { return null; },
    async mGet(keys) { return keys.map(() => null); },
  },
};

test('friend request races, ownership, duel attempt isolation, and sync idempotency', { skip: !url }, async () => {
  const db = new PrismaClient({ datasourceUrl: url });
  const leaderboards = {
    async invalidatePartition() {},
    async invalidateFriends() {},
  };
  const competition = new CompetitionService(db, config, redisStub, leaderboards, {
    async applyAcceptedMatch() { return {}; },
    async applyAbandonPenalty() { return {}; },
    async invalidateRpBoards() {},
  }, {
    async ensureToday() { return {}; },
    async applyOfficialRewards() {
      return {
        first_daily_completion: false,
        rewards: { completion_sc: 0, milestone_sc: 0, total_sc: 0, milestones_claimed: [] },
        streak: null,
      };
    },
  });
  const presence = new PresenceService(redisStub);
  const social = new SocialService(db, config, competition, redisStub, presence, leaderboards);
  const sync = new CloudSyncService(db, config);
  const created = [];
  async function player() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    const suffix = Array.from(randomBytes(6), (byte) => alphabet[byte % alphabet.length]).join('');
    const profile = await db.player.create({
      data: { publicCode: 'OS-' + suffix, profile: { create: {} } },
    });
    created.push(profile.id);
    return profile;
  }
  try {
    const [a, b, c] = await Promise.all([player(), player(), player()]);
    const responses = await Promise.all([
      social.inviteFriend(a.id, { publicCode: b.publicCode }),
      social.inviteFriend(b.id, { publicCode: a.publicCode }),
    ]);
    assert.ok(responses.some(({ state }) => state === 'ACCEPTED'));
    assert.equal((await social.friends(a.id)).items[0].id, b.id);
    assert.equal((await social.friends(b.id)).items.length, 1);
    await assert.rejects(social.respondFriend(c.id, responses[0].id, 'ACCEPTED'), {
      code: 'FRIEND_REQUEST_NOT_FOUND',
    });

    const code = await social.myCode(a.id);
    assert.match(code.public_code, /^OS-[A-HJ-NP-Z2-9]{6}$/);

    const searched = await social.search(a.id, b.publicCode);
    assert.equal(searched.items[0].id, b.id);
    assert.equal(searched.items[0].friendship_status, 'FRIENDS');

    const privacy = await social.updatePrivacy(a.id, {
      show_online_status: false,
      allow_friend_requests: true,
    });
    assert.equal(privacy.show_online_status, false);

    await social.heartbeat(a.id, { status: 'ONLINE' });
    const friends = await social.friends(b.id);
    assert.equal(friends.items[0].presence, 'OFFLINE');

    const invite = await social.inviteDuel(a.id, { publicCode: b.publicCode, durationMs: 3000 });
    await assert.rejects(social.duel(c.id, invite.id), { code: 'DUEL_NOT_FOUND' });
    await assert.rejects(social.respondDuel(a.id, invite.id, 'ACCEPTED'), { code: 'DUEL_ROLE' });
    await social.respondDuel(b.id, invite.id, 'ACCEPTED');
    const starts = await Promise.allSettled([
      social.startDuel(a.id, invite.id),
      social.startDuel(a.id, invite.id),
    ]);
    const accepted = starts.filter((result) => result.status === 'fulfilled');
    assert.equal(accepted.length, 1, JSON.stringify(starts.map((result) => (
      result.status === 'rejected' ? String(result.reason) : result.value
    ))));
    const opponent = await social.startDuel(b.id, invite.id);
    assert.equal(accepted[0].value.seed, opponent.seed);
    await db.competitiveRun.update({
      where: { id: opponent.run_id },
      data: { status: 'ACCEPTED', receipt: { score: 5 } },
    });
    assert.equal((await social.duel(a.id, invite.id)).opponentScore, undefined);
    await db.competitiveRun.update({
      where: { id: accepted[0].value.run_id },
      data: { status: 'ACCEPTED', receipt: { score: 5 } },
    });
    const finished = await social.duel(a.id, invite.id);
    assert.equal(finished.state, 'COMPLETED');
    assert.equal((await db.duelResult.findUnique({ where: { duelId: invite.id } })).winnerId, null);

    await social.block(b.id, { playerId: a.id });
    await assert.rejects(social.inviteDuel(a.id, { publicCode: b.publicCode, durationMs: 3000 }), {
      code: 'PLAYER_UNAVAILABLE',
    });
    assert.equal((await social.friends(a.id)).items.length, 0);

    const deviceId = 'device-local-01';
    const operation = {
      operationId: 'operation-001',
      operationType: 'preferences',
      schemaVersion: 1,
      baseRevision: 0,
      payload: { language: 'tr', high_contrast: true },
    };
    const push = () => sync.push(a.id, { deviceId, operations: [operation] });
    const [first, duplicate] = await Promise.all([push(), push()]);
    assert.equal(first.revision, 1);
    assert.deepEqual(first, duplicate);
    assert.equal((await sync.pull(a.id, deviceId, '0')).operations.length, 1);
    assert.equal((await sync.pull(b.id, deviceId, '0')).operations.length, 0);
    await assert.rejects(sync.push(a.id, {
      deviceId,
      operations: [{ ...operation, operationId: 'operation-002', payload: { language: 'en' } }],
    }), { code: 'SYNC_REVISION_CONFLICT' });
    await assert.rejects(sync.push(a.id, {
      deviceId,
      operations: [{ ...operation, payload: { total_xp: 1000 } }],
    }), { code: 'INVALID_SYNC_OPERATION' });
  } finally {
    await db.player.deleteMany({ where: { id: { in: created } } });
    await db.$disconnect();
  }
});
