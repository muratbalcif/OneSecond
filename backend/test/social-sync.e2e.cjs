const assert = require('node:assert/strict');
const { test } = require('node:test');
const { randomBytes } = require('node:crypto');
const { PrismaClient } = require('@prisma/client');
const { SocialService } = require('../dist/social/social.service');
const { DuelsService } = require('../dist/social/duels.service');
const { PresenceService } = require('../dist/social/presence.service');
const { CloudSyncService } = require('../dist/cloud-sync/cloud-sync.service');
const { CompetitionService } = require('../dist/competitive-runs/competition.service');

const url = process.env.OS10_TEST_DATABASE_URL;
const config = {
  require() {},
  gameCatalog: () => process.env.FULL_GAME_CATALOG_FROM ? 3 : undefined,
  enabled() { return true; },
  ticketSigningKey: Buffer.from('local-e2e-key-at-least-32-bytes-long'),
};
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
  const ratings = {
    async applyAcceptedMatch() { return {}; },
    async applyAbandonPenalty() { return {}; },
    async invalidateRpBoards() {},
  };
  const daily = {
    async ensureToday() { return {}; },
    async applyOfficialRewards() {
      return {
        first_daily_completion: false,
        rewards: { completion_sc: 0, milestone_sc: 0, total_sc: 0, milestones_claimed: [] },
        streak: null,
      };
    },
  };
  const seasons = {
    async reconcile() {},
    async bindSeasonToConfig(config) { return config; },
    async resolveTicketSeasonId() { return null; },
    async applySeasonMatch() {},
    async applySeasonAbandon() {},
    async ensurePlayerRatingTx() {},
  };
  const competition = new CompetitionService(db, config, redisStub, leaderboards, ratings, daily, seasons, {
    async recordAcceptedRun() {},
    async resolveIfReady() {},
  });
  const presence = new PresenceService(redisStub);
  const social = new SocialService(db, config, redisStub, presence, leaderboards);
  const duels = new DuelsService(db, config, redisStub, competition);
  // Wire reverse dependency used after ACCEPTED duel submits in production.
  competition.duels = duels;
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

    await assert.rejects(duels.invite(a.id, { publicCode: c.publicCode }), { code: 'DUEL_FRIEND_REQUIRED' });
    const invite = await duels.invite(a.id, { publicCode: b.publicCode });
    assert.equal(invite.state, 'INVITED');
    assert.equal(invite.ruleset_version, 2);
    await assert.rejects(duels.duel(c.id, invite.id), { code: 'DUEL_NOT_FOUND' });
    await assert.rejects(duels.respond(a.id, invite.id, 'ACCEPTED'), { code: 'DUEL_ROLE' });
    await duels.respond(b.id, invite.id, 'ACCEPTED');
    const starts = await Promise.allSettled([duels.start(a.id, invite.id), duels.start(a.id, invite.id)]);
    const accepted = starts.filter((result) => result.status === 'fulfilled');
    assert.equal(accepted.length, 1, JSON.stringify(starts.map((result) => (
      result.status === 'rejected' ? String(result.reason) : result.value
    ))));
    assert.equal(accepted[0].value.ruleset_version, 2);
    assert.equal(accepted[0].value.generator_version, 2);
    assert.equal(accepted[0].value.seed.length, 32);
    const opponent = await duels.start(b.id, invite.id);
    assert.equal(accepted[0].value.seed, opponent.seed);
    assert.deepEqual(
      (accepted[0].value.rounds || []).map((round) => round.microgame_id),
      (opponent.rounds || []).map((round) => round.microgame_id),
    );

    await db.duelParticipant.update({
      where: { duelId_playerId: { duelId: invite.id, playerId: a.id } },
      data: {
        status: 'COMPLETED', verifiedScore: 120, score: 120,
        correctCount: 8, timeoutCount: 1, reactionMs: 220, completedAt: new Date(),
      },
    });
    let view = await duels.duel(a.id, invite.id);
    assert.equal(view.own_score, 120);
    assert.equal(view.opponent_pending, true);
    assert.equal(view.opponent_score, undefined);

    await db.duelParticipant.update({
      where: { duelId_playerId: { duelId: invite.id, playerId: b.id } },
      data: {
        status: 'COMPLETED', verifiedScore: 90, score: 90,
        correctCount: 7, timeoutCount: 2, reactionMs: 260, completedAt: new Date(),
      },
    });
    await duels.resolveIfReady(invite.id);
    view = await duels.duel(a.id, invite.id);
    assert.equal(view.state, 'COMPLETED');
    assert.equal(view.winner_id, a.id);
    assert.equal(view.opponent_score, 90);
    assert.ok((view.rewards?.total_sc ?? 0) >= 10);

    const rematch = await duels.rematch(a.id, invite.id);
    assert.notEqual(rematch.id, invite.id);
    assert.equal(rematch.state, 'INVITED');

    await social.block(b.id, { playerId: a.id });
    await assert.rejects(duels.invite(a.id, { publicCode: b.publicCode }), { code: 'PLAYER_UNAVAILABLE' });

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
  } finally {
    await db.player.deleteMany({ where: { id: { in: created } } });
    await db.$disconnect();
  }
});
