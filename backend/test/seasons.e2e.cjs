const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { PrismaClient } = require('@prisma/client');
const { SeasonsService } = require('../dist/seasons/seasons.service');
const { LeaderboardService } = require('../dist/leaderboards/leaderboards.service');
const { RankedRatingService } = require('../dist/ranked/rating.service');
const { softResetRp } = require('../dist/seasons/season-config');

const dbUrl = process.env.OS10_TEST_DATABASE_URL;
const flags = {
  require() {},
  gameCatalog: () => process.env.FULL_GAME_CATALOG_FROM ? 3 : undefined,
  enabled(feature) {
    return feature === 'FEATURE_SEASONS' || feature === 'FEATURE_RANKED_PLAY'
      || feature === 'FEATURE_GLOBAL_LEADERBOARDS' || feature === 'FEATURE_COUNTRY_LEADERBOARDS'
      || feature === 'FEATURE_FRIENDS' || feature === 'FEATURE_ONLINE_AUTH';
  },
};
const redis = {
  client: {
    async get() { return null; },
    async set() { return 'OK'; },
    async incr() { return 1; },
  },
};

test('seasons: create/activate/rating/finalize/rewards/idempotent reset', { skip: !dbUrl }, async () => {
  const db = new PrismaClient({ datasourceUrl: dbUrl });
  const boards = new LeaderboardService(db, flags, redis);
  const seasons = new SeasonsService(db, flags, boards);
  const ratings = new RankedRatingService(db, flags, boards, seasons);
  const createdPlayers = [];
  const createdSeasons = [];
  try {
    const admin = await db.player.create({
      data: { publicCode: 'OS-SADMX2', profile: { create: { displayName: 'Admin', country: 'TR' } } },
    });
    createdPlayers.push(admin.id);

    const starts = new Date(Date.now() - 60_000);
    const ends = new Date(Date.now() + 86_400_000);
    // Deterministic ordering: season2 must always have a higher season_number than season1
    // so soft-reset lookup (seasonNumber lt current) finds the finalized predecessor.
    const baseNumber = 900_000 + Math.floor(Math.random() * 50_000);
    const season = await seasons.create(admin.id, {
      season_number: baseNumber,
      code: `season_t_${randomUUID().slice(0, 8)}`,
      title_key: 'OS24_SEASON_TITLE_01',
      description_key: 'OS24_SEASON_DESC_01',
      starts_at: starts.toISOString(),
      ends_at: ends.toISOString(),
    });
    createdSeasons.push(season.id);
    assert.equal(season.status, 'DRAFT');

    await seasons.schedule(admin.id, season.id);
    const activated = await seasons.activate(season.id, { adminId: admin.id });
    assert.equal(activated.status, 'ACTIVE');

    // Single active season guard.
    const clash = await seasons.create(admin.id, {
      season_number: baseNumber + 1,
      code: `season_x_${randomUUID().slice(0, 8)}`,
      title_key: 'OS24_SEASON_TITLE_01',
      description_key: 'OS24_SEASON_DESC_01',
      starts_at: starts.toISOString(),
      ends_at: ends.toISOString(),
    });
    createdSeasons.push(clash.id);
    await seasons.schedule(admin.id, clash.id);
    await assert.rejects(
      () => seasons.activate(clash.id, { adminId: admin.id }),
      (error) => error && (error.code === 'ACTIVE_SEASON_EXISTS' || /already active/i.test(String(error))),
    );

    const player = await db.player.create({
      data: {
        publicCode: 'OS-SPLYX2',
        profile: { create: { displayName: 'Season Player', country: 'TR' } },
        credential: { create: { username: 'Season_P', normalizedUsername: 'season_p', passwordHash: 'x', recoveryCodeHash: 'x' } },
        progression: { create: { snapshot: { profile: { total_xp: 250 } } } },
        rankedRating: {
          create: {
            ratingPoints: 1200, league: 'gold',
            highestRatingPoints: 1200, highestLeague: 'gold', totalMatches: 5,
          },
        },
      },
    });
    createdPlayers.push(player.id);

    // First-ish season number still carries rating when seasonNumber != historical;
    // force ensure with ACTIVE season for this player via rated match path.
    await db.$transaction(async (tx) => {
      await seasons.ensurePlayerRatingTx(tx, {
        id: season.id, seasonNumber: 1, status: 'ACTIVE',
      }, player.id);
    });
    let spr = await db.seasonPlayerRating.findUnique({
      where: { seasonId_playerId: { seasonId: season.id, playerId: player.id } },
    });
    assert.equal(spr.initialRating, 1200);
    assert.equal(spr.currentRating, 1200);

    // Simulate verified matches for eligibility.
    await db.seasonPlayerRating.update({
      where: { seasonId_playerId: { seasonId: season.id, playerId: player.id } },
      data: { verifiedMatches: 10, currentRating: 1420, currentLeague: 'gold', highestRating: 1420, highestLeague: 'gold' },
    });
    await db.rankedRating.update({
      where: { playerId: player.id },
      data: { ratingPoints: 1420, league: 'gold', highestRatingPoints: 1420 },
    });

    const me = await seasons.me(player.id, season.id);
    assert.equal(me.rating.current_rating, 1420);
    assert.equal(me.rating.eligible, true);
    assert.equal(me.estimated_reward.sc, 500);

    const board = await seasons.leaderboard(player.id, season.id, { scope: 'global' });
    assert.equal(board.entries.find((entry) => entry.public_code === 'OS-SPLYX2')?.display_name, 'Season_P');
    const rp = await boards.rpBoard(player.id, {}, 'self');
    assert.equal(rp.entries[0]?.display_name, 'Season_P');

    await db.competitiveSeason.update({
      where: { id: season.id },
      data: { endsAt: new Date(Date.now() - 1000) },
    });
    const finalized = await seasons.beginFinalization(season.id, { adminId: admin.id });
    assert.equal(finalized.status, 'COMPLETED');

    spr = await db.seasonPlayerRating.findUnique({
      where: { seasonId_playerId: { seasonId: season.id, playerId: player.id } },
    });
    assert.equal(spr.finalRating, 1420);
    assert.equal(spr.finalLeague, 'gold');

    const reward = await db.seasonReward.findUnique({
      where: { seasonId_playerId: { seasonId: season.id, playerId: player.id } },
    });
    assert.equal(reward.status, 'GRANTED');
    assert.equal(reward.scAmount, 500);
    const wallet = await db.currencyWallet.findUnique({ where: { playerId: player.id } });
    assert.ok(wallet.balance >= 500);
    const cosmetics = await db.cosmeticEntitlement.findMany({ where: { playerId: player.id } });
    assert.ok(cosmetics.some((row) => row.cosmeticId === 'season_01_gold_frame'));

    // Duplicate finalize / grant is idempotent.
    const again = await seasons.beginFinalization(season.id, { adminId: admin.id });
    assert.equal(again.status, 'COMPLETED');
    const wallet2 = await db.currencyWallet.findUnique({ where: { playerId: player.id } });
    assert.equal(wallet2.balance, wallet.balance);

    const ack = await seasons.acknowledge(player.id, season.id);
    assert.equal(ack.reward.status, 'ACKNOWLEDGED');

    // Soft reset math for next season.
    assert.equal(softResetRp(spr.finalRating), 852);

    // Season 2 soft reset lazy init preserves lifetime highs.
    // Cancel the clash season so reconcile cannot auto-activate it after season1 completes.
    await db.competitiveSeason.update({
      where: { id: clash.id },
      data: { status: 'CANCELLED' },
    });
    const season2 = await seasons.create(admin.id, {
      season_number: baseNumber + 2,
      code: `season_y_${randomUUID().slice(0, 8)}`,
      title_key: 'OS24_SEASON_TITLE_02',
      description_key: 'OS24_SEASON_DESC_02',
      starts_at: new Date().toISOString(),
      ends_at: new Date(Date.now() + 86_400_000).toISOString(),
    });
    createdSeasons.push(season2.id);
    await seasons.schedule(admin.id, season2.id);
    await seasons.activate(season2.id, { adminId: admin.id });
    await db.$transaction(async (tx) => {
      await seasons.ensurePlayerRatingTx(tx, {
        id: season2.id, seasonNumber: season2.season_number, status: 'ACTIVE',
      }, player.id);
    });
    const next = await db.seasonPlayerRating.findUnique({
      where: { seasonId_playerId: { seasonId: season2.id, playerId: player.id } },
    });
    // Soft reset uses latest finalized row with lower season number.
    assert.equal(next.initialRating, softResetRp(1420));
    const lifetime = await db.rankedRating.findUnique({ where: { playerId: player.id } });
    assert.equal(lifetime.highestRatingPoints, 1420);
    assert.equal(lifetime.ratingPoints, softResetRp(1420));

    // Closed season late rating event does not mutate finals.
    await db.$transaction(async (tx) => {
      const run = await tx.competitiveRun.create({
        data: {
          playerId: player.id,
          partition: 'ranked-test',
          config: { mode_id: 'ranked', season_id: season.id },
          seed: 'a'.repeat(32),
          issuedAt: new Date(),
          expiresAt: new Date(Date.now() + 60_000),
          status: 'STARTED',
        },
      });
      const receipt = await ratings.applyAcceptedMatch(
        tx, player.id, run.id, 8, [], 3000, season.id,
      );
      assert.equal(receipt.rating_delta, 0);
    });
    const frozen = await db.seasonPlayerRating.findUnique({
      where: { seasonId_playerId: { seasonId: season.id, playerId: player.id } },
    });
    assert.equal(frozen.finalRating, 1420);
  } finally {
    for (const id of createdSeasons) {
      await db.seasonReward.deleteMany({ where: { seasonId: id } }).catch(() => undefined);
      await db.seasonPlayerRating.deleteMany({ where: { seasonId: id } }).catch(() => undefined);
      await db.seasonFinalizationJob.deleteMany({ where: { seasonId: id } }).catch(() => undefined);
      await db.rankedRatingEvent.deleteMany({ where: { seasonId: id } }).catch(() => undefined);
      await db.competitiveSeason.delete({ where: { id } }).catch(() => undefined);
    }
    for (const id of createdPlayers) {
      await db.currencyTransaction.deleteMany({ where: { playerId: id } }).catch(() => undefined);
      await db.currencyWallet.deleteMany({ where: { playerId: id } }).catch(() => undefined);
      await db.cosmeticEntitlement.deleteMany({ where: { playerId: id } }).catch(() => undefined);
      await db.playerEntitlement.deleteMany({ where: { playerId: id } }).catch(() => undefined);
      await db.rankedRatingEvent.deleteMany({ where: { playerId: id } }).catch(() => undefined);
      await db.competitiveRun.deleteMany({ where: { playerId: id } }).catch(() => undefined);
      await db.socialNotification.deleteMany({ where: { playerId: id } }).catch(() => undefined);
      await db.pushOutbox.deleteMany({ where: { playerId: id } }).catch(() => undefined);
      await db.playerDevice.deleteMany({ where: { playerId: id } }).catch(() => undefined);
      await db.auditLog.deleteMany({ where: { playerId: id } }).catch(() => undefined);
      await db.player.delete({ where: { id } }).catch(() => undefined);
    }
    await db.$disconnect();
  }
});
