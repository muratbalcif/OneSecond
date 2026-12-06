import { Injectable, Logger } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { randomUUID } from 'node:crypto';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import { leagueFor, progressTowardNext } from '../ranked/leagues';
import {
  leagueLadder, rewardForLeague, rulesFor, SEASON_DEFAULTS, SEASON_RESET, SEASON_REWARDS, softResetRp,
} from './season-config';

const ACTIVE = 'ACTIVE';
const FINALIZING = 'FINALIZING';
const COMPLETED = 'COMPLETED';
const SCHEDULED = 'SCHEDULED';
const DRAFT = 'DRAFT';
const ARCHIVED = 'ARCHIVED';
const CANCELLED = 'CANCELLED';
const BATCH = 200;

const UUID_RE = /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;

@Injectable()
export class SeasonsService {
  private readonly log = new Logger(SeasonsService.name);

  constructor(
    private readonly db: PrismaService,
    private readonly config: Config,
    private readonly leaderboards: LeaderboardService,
  ) {}

  requireSeasons() {
    this.config.require('FEATURE_SEASONS');
    this.config.require('FEATURE_RANKED_PLAY');
  }

  async reconcile(): Promise<void> {
    if (!this.config.enabled('FEATURE_SEASONS')) return;
    const now = new Date();
    const due = await this.db.competitiveSeason.findMany({
      where: {
        OR: [
          { status: SCHEDULED, startsAt: { lte: now } },
          { status: ACTIVE, endsAt: { lte: now } },
          { status: FINALIZING },
        ],
      },
      orderBy: { startsAt: 'asc' },
      take: 5,
    });
    for (const season of due) {
      try {
        if (season.status === SCHEDULED && season.startsAt <= now) {
          await this.activate(season.id, { system: true });
        } else if (season.status === ACTIVE && season.endsAt <= now) {
          await this.beginFinalization(season.id, { system: true });
        } else if (season.status === FINALIZING) {
          await this.processFinalization(season.id);
        }
      } catch (error) {
        this.log.warn(`Season reconcile failed for ${season.id}: ${String(error)}`);
      }
    }
    await this.notifySeasonEndingSoon(now).catch((error) => {
      this.log.warn(`Season ending notify failed: ${String(error)}`);
    });
  }

  async list() {
    this.requireSeasons();
    await this.reconcile();
    // Public list never exposes DRAFT/CANCELLED season metadata.
    const rows = await this.db.competitiveSeason.findMany({
      where: { status: { in: [SCHEDULED, ACTIVE, FINALIZING, COMPLETED, ARCHIVED] } },
      orderBy: { seasonNumber: 'desc' },
      take: 50,
    });
    return {
      server_time: new Date().toISOString(),
      seasons: rows.map((row) => this.publicSeason(row)),
    };
  }

  async current() {
    this.requireSeasons();
    await this.reconcile();
    const season = await this.findActiveOrFinalizing();
    return {
      server_time: new Date().toISOString(),
      season: season ? this.publicSeason(season) : null,
      leagues: leagueLadder(),
      rewards: this.rewardPreview(season?.code ?? 'season_01', season),
      reset: { version: SEASON_RESET.version, factor: rulesFor(season).resetFactor },
    };
  }

  async byId(id: string) {
    this.requireSeasons();
    const season = await this.mustSeason(id);
    return {
      server_time: new Date().toISOString(),
      season: this.publicSeason(season),
      leagues: leagueLadder(),
      rewards: this.rewardPreview(season.code, season),
    };
  }

  async me(playerId: string, seasonId?: string) {
    this.requireSeasons();
    await this.reconcile();
    const season = seasonId
      ? await this.mustSeason(seasonId)
      : await this.findActiveOrFinalizing();
    if (!season) {
      return {
        server_time: new Date().toISOString(),
        season: null,
        rating: null,
        ranks: null,
        reward: null,
      };
    }
    const rating = await this.ensurePlayerRating(season.id, playerId, season);
    const ranks = await this.playerRanks(season.id, playerId);
    const reward = await this.db.seasonReward.findUnique({
      where: { seasonId_playerId: { seasonId: season.id, playerId } },
    });
    const progress = progressTowardNext(rating.currentRating);
    return {
      server_time: new Date().toISOString(),
      season: this.publicSeason(season),
      rating: {
        initial_rating: rating.initialRating,
        current_rating: rating.currentRating,
        highest_rating: rating.highestRating,
        current_league: rating.currentLeague,
        highest_league: rating.highestLeague,
        verified_matches: rating.verifiedMatches,
        final_rating: rating.finalRating,
        final_league: rating.finalLeague,
        next_league: progress.next?.id ?? null,
        next_league_min_rp: progress.next?.min_rp ?? null,
        progress_earned: progress.earned,
        progress_required: progress.required,
        eligibility_matches_required: rulesFor(season).minVerifiedMatches,
        eligible: rating.verifiedMatches >= rulesFor(season).minVerifiedMatches,
      },
      ranks,
      reward: reward ? this.publicReward(reward) : null,
      estimated_reward: this.estimateReward(season, rating),
    };
  }

  async history(playerId: string, cursor?: string) {
    this.requireSeasons();
    const take = 21;
    const rows = await this.db.seasonPlayerRating.findMany({
      where: {
        playerId,
        finalRating: { not: null },
        ...(cursor ? { season: { seasonNumber: { lt: Number(cursor) } } } : {}),
      },
      include: { season: true },
      orderBy: { season: { seasonNumber: 'desc' } },
      take,
    });
    const rewards = await this.db.seasonReward.findMany({
      where: {
        playerId,
        seasonId: { in: rows.map((row) => row.seasonId) },
      },
    });
    const bySeason = new Map(rewards.map((row) => [row.seasonId, row]));
    const items = rows.slice(0, 20).map((row) => ({
      season: this.publicSeason(row.season),
      final_rating: row.finalRating,
      final_league: row.finalLeague,
      highest_rating: row.highestRating,
      highest_league: row.highestLeague,
      verified_matches: row.verifiedMatches,
      global_rank: row.globalRank,
      country_rank: row.countryRank,
      reward: bySeason.has(row.seasonId) ? this.publicReward(bySeason.get(row.seasonId)!) : null,
    }));
    const last = items[items.length - 1];
    return {
      server_time: new Date().toISOString(),
      items,
      next_cursor: rows.length > 20 && last ? String(last.season.season_number) : null,
    };
  }

  async myRewards(playerId: string) {
    this.requireSeasons();
    await this.reconcile();
    const rows = await this.db.seasonReward.findMany({
      where: { playerId, status: { in: ['GRANTED', 'PENDING', 'FAILED', 'ACKNOWLEDGED'] } },
      include: { season: true },
      orderBy: { season: { seasonNumber: 'desc' } },
      take: 50,
    });
    return {
      server_time: new Date().toISOString(),
      items: rows.map((row) => ({
        season: this.publicSeason(row.season),
        reward: this.publicReward(row),
      })),
    };
  }

  async acknowledge(playerId: string, seasonId: string) {
    this.requireSeasons();
    const id = this.uuid(seasonId);
    const reward = await this.db.seasonReward.findUnique({
      where: { seasonId_playerId: { seasonId: id, playerId } },
    });
    if (!reward) throw new ApiError(404, 'NO_SEASON_REWARD', 'No season reward is available.');
    if (reward.status === 'ACKNOWLEDGED') return { reward: this.publicReward(reward) };
    if (reward.status !== 'GRANTED') {
      throw new ApiError(409, 'REWARD_NOT_READY', 'The season reward cannot be acknowledged yet.');
    }
    const updated = await this.db.seasonReward.update({
      where: { seasonId_playerId: { seasonId: id, playerId } },
      data: {
        status: 'ACKNOWLEDGED',
        acknowledgedAt: new Date(),
        claimedAt: reward.claimedAt ?? new Date(),
      },
    });
    return { reward: this.publicReward(updated) };
  }

  async leaderboard(playerId: string, seasonId: string, query: {
    scope?: string; country?: string; cursor?: string; view?: string;
  }) {
    this.requireSeasons();
    const season = await this.mustSeason(seasonId);
    return this.leaderboards.seasonBoard(playerId, season.id, {
      scope: query.scope ?? 'global',
      country: query.country,
      cursor: query.cursor,
      view: (query.view as 'page' | 'self' | 'near') ?? 'page',
      immutable: season.status === COMPLETED || season.status === ARCHIVED,
    });
  }

  // --- Admin / ops ---

  async create(adminId: string, input: {
    season_number?: number;
    code?: string;
    title_key?: string;
    description_key?: string;
    name_key?: string;
    starts_at?: string;
    ends_at?: string;
    theme?: Record<string, unknown>;
  }) {
    this.requireSeasons();
    const number = input.season_number
      ?? ((await this.db.competitiveSeason.aggregate({ _max: { seasonNumber: true } }))._max.seasonNumber ?? 0) + 1;
    const code = input.code ?? `${SEASON_DEFAULTS.codePrefix}${String(number).padStart(2, '0')}`;
    const titleKey = input.title_key ?? `OS24_SEASON_TITLE_${String(number).padStart(2, '0')}`;
    const descriptionKey = input.description_key
      ?? `OS24_SEASON_DESC_${String(number).padStart(2, '0')}`;
    const nameKey = input.name_key ?? titleKey;
    const startsAt = input.starts_at ? new Date(input.starts_at) : null;
    const endsAt = input.ends_at ? new Date(input.ends_at)
      : startsAt ? new Date(startsAt.getTime() + SEASON_DEFAULTS.durationDays * 86_400_000) : null;
    if (!startsAt || !endsAt || !(startsAt < endsAt)) {
      throw new ApiError(400, 'INVALID_SEASON_WINDOW', 'Season start/end must be a valid UTC window.');
    }
    try {
      const season = await this.db.competitiveSeason.create({
        data: {
          id: randomUUID(),
          seasonNumber: number,
          code,
          nameKey,
          titleKey,
          descriptionKey,
          themeConfig: (input.theme ?? { palette: 'neon', accent: 'cyan' }) as Prisma.InputJsonValue,
          startsAt,
          endsAt,
          status: DRAFT,
          rulesetVersion: 2,
          rewardPolicyVersion: SEASON_REWARDS.version,
          resetConfigVersion: SEASON_RESET.version,
        },
      });
      await this.audit(adminId, 'SEASON_CREATED', { season_id: season.id, code });
      return this.publicSeason(season);
    } catch (error) {
      if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') {
        throw new ApiError(409, 'SEASON_EXISTS', 'A season with that number or code already exists.');
      }
      throw error;
    }
  }

  async schedule(adminId: string, id: string, startsAt?: string, endsAt?: string) {
    this.requireSeasons();
    const season = await this.mustSeason(id);
    if (![DRAFT, SCHEDULED].includes(season.status)) {
      throw new ApiError(409, 'SEASON_LOCKED', 'Only draft/scheduled seasons can be rescheduled.');
    }
    const start = startsAt ? new Date(startsAt) : season.startsAt;
    const end = endsAt ? new Date(endsAt) : new Date(start.getTime() + SEASON_DEFAULTS.durationDays * 86_400_000);
    if (!(start < end)) {
      throw new ApiError(400, 'INVALID_SEASON_WINDOW', 'Season start/end must be a valid UTC window.');
    }
    const updated = await this.db.competitiveSeason.update({
      where: { id: season.id },
      data: { startsAt: start, endsAt: end, status: SCHEDULED },
    });
    await this.audit(adminId, 'SEASON_SCHEDULED', { season_id: id, starts_at: start, ends_at: end });
    return this.publicSeason(updated);
  }

  async activate(id: string, opts: { adminId?: string; system?: boolean } = {}) {
    this.requireSeasons();
    const season = await this.mustSeason(id);
    if (season.status === ACTIVE) return this.publicSeason(season);
    if (![DRAFT, SCHEDULED].includes(season.status)) {
      throw new ApiError(409, 'SEASON_LOCKED', 'Season cannot be activated from its current status.');
    }
    const now = new Date();
    if (season.startsAt > now && !opts.adminId) {
      throw new ApiError(409, 'SEASON_NOT_DUE', 'Season start time has not been reached.');
    }
    const active = await this.db.competitiveSeason.findFirst({
      where: { status: { in: [ACTIVE, FINALIZING] }, id: { not: season.id } },
    });
    if (active) {
      throw new ApiError(409, 'ACTIVE_SEASON_EXISTS', 'Another ranked season is already active.');
    }
    const claimed = await this.db.competitiveSeason.updateMany({
      where: { id: season.id, status: { in: [DRAFT, SCHEDULED] } },
      data: { status: ACTIVE },
    });
    if (!claimed.count) {
      const current = await this.mustSeason(id);
      return this.publicSeason(current);
    }
    // First season: carry over existing RankedRating without soft reset.
    // Later seasons: soft reset is applied lazily via ensurePlayerRating.
    await this.audit(opts.adminId ?? null, 'SEASON_ACTIVATED', {
      season_id: id, system: Boolean(opts.system), first_season: season.seasonNumber === 1,
    });
    await this.notifySeasonStarted(id).catch((error) => {
      this.log.warn(`Season started notify failed: ${String(error)}`);
    });
    return this.publicSeason(await this.mustSeason(id));
  }

  async beginFinalization(id: string, opts: { adminId?: string; system?: boolean } = {}) {
    this.requireSeasons();
    const season = await this.mustSeason(id);
    if (season.status === COMPLETED || season.status === ARCHIVED) {
      return { status: season.status };
    }
    if (season.status === FINALIZING) {
      return this.processFinalization(id);
    }
    if (season.status !== ACTIVE) {
      throw new ApiError(409, 'SEASON_NOT_ACTIVE', 'Only an active season can enter finalization.');
    }
    if (season.endsAt > new Date() && !opts.adminId) {
      throw new ApiError(409, 'SEASON_OPEN', 'The season is still active.');
    }
    const moved = await this.db.competitiveSeason.updateMany({
      where: { id: season.id, status: ACTIVE },
      data: { status: FINALIZING },
    });
    if (!moved.count) return this.processFinalization(id);
    await this.db.seasonFinalizationJob.upsert({
      where: { seasonId: season.id },
      create: { seasonId: season.id, status: 'RUNNING', startedAt: new Date() },
      update: { status: 'RUNNING', startedAt: new Date(), completedAt: null },
    });
    await this.audit(opts.adminId ?? null, 'SEASON_FINALIZING', { season_id: id, system: Boolean(opts.system) });
    return this.processFinalization(id);
  }

  async processFinalization(id: string) {
    const season = await this.mustSeason(id);
    if (season.status !== FINALIZING) {
      return { status: season.status };
    }
    const job = await this.db.seasonFinalizationJob.upsert({
      where: { seasonId: season.id },
      create: { seasonId: season.id, status: 'RUNNING', startedAt: new Date() },
      update: {},
    });
    let cursor = job.cursor ?? '';
    let processed = job.processedCount;
    let failed = job.failedCount;

    // Snapshot ranks for players who participated.
    for (;;) {
      const batch = await this.db.seasonPlayerRating.findMany({
        where: {
          seasonId: season.id,
          verifiedMatches: { gt: 0 },
          ...(cursor ? { playerId: { gt: cursor } } : {}),
        },
        orderBy: { playerId: 'asc' },
        take: BATCH,
      });
      if (!batch.length) break;
      for (const row of batch) {
        try {
          await this.finalizePlayer(season, row.playerId);
          processed += 1;
        } catch (error) {
          failed += 1;
          this.log.warn(`Finalize player ${row.playerId} failed: ${String(error)}`);
        }
      }
      const last = batch[batch.length - 1];
      if (!last) break;
      cursor = last.playerId;
      await this.db.seasonFinalizationJob.update({
        where: { seasonId: season.id },
        data: { cursor, processedCount: processed, failedCount: failed },
      });
    }

    await this.db.competitiveSeason.update({
      where: { id: season.id },
      data: { status: COMPLETED },
    });
    await this.db.seasonFinalizationJob.update({
      where: { seasonId: season.id },
      data: { status: 'COMPLETED', completedAt: new Date(), processedCount: processed, failedCount: failed },
    });
    await this.leaderboards.invalidatePartition(`season-rp:${season.id}`);
    await this.notifySeasonCompleted(season.id);
    return { status: COMPLETED, processed, failed };
  }

  async retryFailedRewards(adminId: string, seasonId: string) {
    this.requireSeasons();
    const id = this.uuid(seasonId);
    const failed = await this.db.seasonReward.findMany({
      where: { seasonId: id, status: 'FAILED' },
      take: 500,
    });
    let retried = 0;
    for (const row of failed) {
      await this.grantReward(id, row.playerId);
      retried += 1;
    }
    await this.audit(adminId, 'SEASON_REWARD_RETRY', { season_id: id, count: retried });
    return { retried };
  }

  async archive(adminId: string, seasonId: string) {
    this.requireSeasons();
    const season = await this.mustSeason(seasonId);
    if (season.status !== COMPLETED) {
      throw new ApiError(409, 'SEASON_NOT_COMPLETED', 'Only completed seasons can be archived.');
    }
    const updated = await this.db.competitiveSeason.update({
      where: { id: season.id },
      data: { status: ARCHIVED },
    });
    await this.audit(adminId, 'SEASON_ARCHIVED', { season_id: season.id });
    return this.publicSeason(updated);
  }

  async status(id: string) {
    this.requireSeasons();
    const season = await this.mustSeason(id);
    const job = await this.db.seasonFinalizationJob.findUnique({ where: { seasonId: season.id } });
    const participants = await this.db.seasonPlayerRating.count({
      where: { seasonId: season.id, verifiedMatches: { gt: 0 } },
    });
    const rewards = await this.db.seasonReward.groupBy({
      by: ['status'],
      where: { seasonId: season.id },
      _count: true,
    });
    return {
      season: this.publicSeason(season),
      participants,
      finalization: job,
      rewards: Object.fromEntries(rewards.map((row) => [row.status, row._count])),
    };
  }

  // --- Rating hooks (called from RankedRatingService inside a transaction) ---

  async resolveTicketSeasonId(
    db: Prisma.TransactionClient | PrismaService = this.db,
  ): Promise<string | null> {
    if (!this.config.enabled('FEATURE_SEASONS')) return null;
    const now = new Date();
    const season = await db.competitiveSeason.findFirst({
      where: { status: ACTIVE, startsAt: { lte: now }, endsAt: { gt: now } },
      orderBy: { startsAt: 'desc' },
    });
    return season?.id ?? null;
  }

  async bindSeasonToConfig(config: Record<string, unknown>): Promise<Record<string, unknown>> {
    if (config.mode_id !== 'ranked' || !this.config.enabled('FEATURE_SEASONS')) return config;
    const seasonId = await this.resolveTicketSeasonId();
    if (!seasonId) return config;
    return { ...config, season_id: seasonId };
  }

  async applySeasonMatch(
    db: Prisma.TransactionClient,
    playerId: string,
    seasonId: string | null | undefined,
    newRating: number,
    newLeague: string,
  ): Promise<void> {
    if (!seasonId || !this.config.enabled('FEATURE_SEASONS')) return;
    const season = await db.competitiveSeason.findUnique({ where: { id: seasonId } });
    if (!season || ![ACTIVE, FINALIZING].includes(season.status)) return;
    await this.ensurePlayerRatingTx(db, season, playerId);
    const current = await db.seasonPlayerRating.findUniqueOrThrow({
      where: { seasonId_playerId: { seasonId, playerId } },
    });
    if (current.finalRating != null) return; // immutable after finalization snapshot
    const highest = Math.max(current.highestRating, newRating);
    await db.seasonPlayerRating.update({
      where: { seasonId_playerId: { seasonId, playerId } },
      data: {
        currentRating: newRating,
        currentLeague: newLeague,
        highestRating: highest,
        highestLeague: leagueFor(highest).id,
        verifiedMatches: { increment: 1 },
      },
    });
  }

  async applySeasonAbandon(
    db: Prisma.TransactionClient,
    playerId: string,
    seasonId: string | null | undefined,
    newRating: number,
    newLeague: string,
  ): Promise<void> {
    if (!seasonId || !this.config.enabled('FEATURE_SEASONS')) return;
    const season = await db.competitiveSeason.findUnique({ where: { id: seasonId } });
    if (!season || ![ACTIVE, FINALIZING].includes(season.status)) return;
    await this.ensurePlayerRatingTx(db, season, playerId);
    const current = await db.seasonPlayerRating.findUniqueOrThrow({
      where: { seasonId_playerId: { seasonId, playerId } },
    });
    if (current.finalRating != null) return;
    await db.seasonPlayerRating.update({
      where: { seasonId_playerId: { seasonId, playerId } },
      data: { currentRating: newRating, currentLeague: newLeague },
    });
  }

  // --- Internals ---

  private async finalizePlayer(
    season: { id: string; code: string; seasonNumber: number; rulesConfig?: unknown },
    playerId: string,
  ) {
    await this.db.$transaction(async (tx) => {
      const rating = await tx.seasonPlayerRating.findUnique({
        where: { seasonId_playerId: { seasonId: season.id, playerId } },
      });
      if (!rating || rating.finalRating != null) return;
      const finalRating = rating.currentRating;
      const finalLeague = rating.currentLeague;
      const ranks = await this.computeRanksTx(tx, season.id, playerId, finalRating);
      await tx.seasonPlayerRating.update({
        where: { seasonId_playerId: { seasonId: season.id, playerId } },
        data: {
          finalRating,
          finalLeague,
          globalRank: ranks.global,
          countryRank: ranks.country,
        },
      });

      const eligible = rating.verifiedMatches >= rulesFor(season).minVerifiedMatches;
      if (!eligible) {
        await tx.seasonReward.upsert({
          where: { seasonId_playerId: { seasonId: season.id, playerId } },
          create: {
            seasonId: season.id,
            playerId,
            entitlementId: `season_reward:${season.id}`,
            status: 'NOT_ELIGIBLE',
            finalLeague,
            finalRating,
            scAmount: 0,
            cosmetics: [],
          },
          update: {
            status: 'NOT_ELIGIBLE',
            finalLeague,
            finalRating,
            scAmount: 0,
            cosmetics: [],
          },
        });
        return;
      }

      const reward = rewardForLeague(finalLeague, season.code, rulesFor(season));
      await tx.seasonReward.upsert({
        where: { seasonId_playerId: { seasonId: season.id, playerId } },
        create: {
          seasonId: season.id,
          playerId,
          entitlementId: `season_reward:${season.id}`,
          status: 'PENDING',
          finalLeague,
          finalRating,
          scAmount: reward.sc,
          cosmetics: reward.cosmetics,
        },
        update: {
          status: 'PENDING',
          finalLeague,
          finalRating,
          scAmount: reward.sc,
          cosmetics: reward.cosmetics,
          failureReason: null,
        },
      });
    });
    await this.grantReward(season.id, playerId);
  }

  private async grantReward(seasonId: string, playerId: string) {
    try {
      await this.db.$transaction(async (tx) => {
        await tx.$executeRaw`SELECT 1 FROM "SeasonReward" WHERE "seasonId" = ${seasonId}::uuid AND "playerId" = ${playerId}::uuid FOR UPDATE`;
        const reward = await tx.seasonReward.findUnique({
          where: { seasonId_playerId: { seasonId, playerId } },
        });
        if (!reward || reward.status === 'GRANTED' || reward.status === 'ACKNOWLEDGED'
          || reward.status === 'NOT_ELIGIBLE') {
          return;
        }
        const cosmetics = Array.isArray(reward.cosmetics)
          ? reward.cosmetics.filter((item): item is string => typeof item === 'string')
          : [];
        if (reward.scAmount > 0) {
          await tx.currencyWallet.upsert({
            where: { playerId },
            create: { playerId, balance: 0 },
            update: {},
          });
          const txId = `season_reward:${seasonId}:${playerId}:sc`;
          const existing = await tx.currencyTransaction.findUnique({
            where: { playerId_id: { playerId, id: txId } },
          });
          if (!existing) {
            await tx.currencyTransaction.create({
              data: {
                playerId,
                id: txId,
                transactionType: 'EARN',
                amount: reward.scAmount,
                sourceType: 'season_reward',
                sourceId: seasonId,
                synchronizationStatus: 'SERVER_CONFIRMED',
              },
            });
            await tx.currencyWallet.update({
              where: { playerId },
              data: { balance: { increment: reward.scAmount }, revision: { increment: 1 } },
            });
          }
        }
        if (cosmetics.length) {
          await tx.cosmeticEntitlement.createMany({
            data: cosmetics.map((cosmeticId) => ({
              playerId,
              cosmeticId,
              acquisitionSource: 'season_reward',
              sourceTransactionId: `season_reward:${seasonId}:${playerId}`,
              ownershipScope: 'SERVER_CONFIRMED',
              catalogVersion: 1,
            })),
            skipDuplicates: true,
          });
        }
        await tx.playerEntitlement.createMany({
          data: { playerId, entitlementId: reward.entitlementId },
          skipDuplicates: true,
        });
        await tx.seasonReward.update({
          where: { seasonId_playerId: { seasonId, playerId } },
          data: { status: 'GRANTED', grantedAt: new Date(), failureReason: null },
        });
        await tx.socialNotification.createMany({
          data: {
            playerId,
            kind: 'SEASON_REWARD_GRANTED',
            dedupeKey: `season_reward:${seasonId}`,
            payload: {
              season_id: seasonId,
              sc: reward.scAmount,
              cosmetics,
              final_league: reward.finalLeague,
            },
          },
          skipDuplicates: true,
        });
        const { enqueuePushOutbox } = await import('../notifications/outbox');
        await enqueuePushOutbox(tx, playerId, 'SEASON_REWARD_GRANTED', `season_reward:${seasonId}`, {
          season_id: seasonId,
          sc: reward.scAmount,
          final_league: reward.finalLeague,
        });
      }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
    } catch (error) {
      await this.db.seasonReward.updateMany({
        where: { seasonId, playerId, status: { in: ['PENDING', 'FAILED'] } },
        data: { status: 'FAILED', failureReason: String(error).slice(0, 90) },
      });
      throw error;
    }
  }

  private async ensurePlayerRating(seasonId: string, playerId: string, season?: {
    id: string; seasonNumber: number; status: string;
  }) {
    const existing = await this.db.seasonPlayerRating.findUnique({
      where: { seasonId_playerId: { seasonId, playerId } },
    });
    if (existing) return existing;
    const resolved = season ?? await this.mustSeason(seasonId);
    return this.db.$transaction((tx) => this.ensurePlayerRatingTx(tx, resolved, playerId));
  }

  async ensurePlayerRatingTx(
    db: Prisma.TransactionClient,
    season: { id: string; seasonNumber: number; status: string },
    playerId: string,
  ) {
    const existing = await db.seasonPlayerRating.findUnique({
      where: { seasonId_playerId: { seasonId: season.id, playerId } },
    });
    if (existing) return existing;

    await db.rankedRating.upsert({
      where: { playerId }, create: { playerId }, update: {},
    });
    const lifetime = await db.rankedRating.findUniqueOrThrow({ where: { playerId } });

    let initial = 0;
    let applySoftReset = false;
    if (season.seasonNumber === 1) {
      // First season migration: preserve existing seasonless RP.
      initial = lifetime.ratingPoints;
    } else if (season.status === ACTIVE) {
      const previous = await db.seasonPlayerRating.findFirst({
        where: {
          playerId,
          finalRating: { not: null },
          season: { seasonNumber: { lt: season.seasonNumber } },
        },
        orderBy: { season: { seasonNumber: 'desc' } },
      });
      if (previous?.finalRating != null) {
        const own = await db.competitiveSeason.findUnique({ where: { id: season.id }, select: { rulesConfig: true } });
        initial = softResetRp(previous.finalRating, rulesFor(own).resetFactor);
        applySoftReset = true;
      } else {
        initial = 0;
      }
    }

    const league = leagueFor(initial).id;
    const created = await db.seasonPlayerRating.create({
      data: {
        seasonId: season.id,
        playerId,
        initialRating: initial,
        currentRating: initial,
        highestRating: initial,
        currentLeague: league,
        highestLeague: league,
        resetApplied: true,
      },
    });

    if (applySoftReset && season.status === ACTIVE) {
      // Soft-reset the live RankedRating once per season transition.
      const resetEventId = `season_reset:${season.id}:${playerId}`;
      const already = await db.rankedRatingEvent.findFirst({
        where: { playerId, eventKind: 'season_reset', seasonId: season.id },
      });
      if (!already) {
        // Use a synthetic competitive run marker via event without run when possible —
        // RankedRatingEvent requires competitiveRunId unique. Store reset as RankedRating
        // update only + SeasonPlayerRating.resetApplied; ledger via currency-like uniqueness
        // is SeasonPlayerRating.resetApplied. Also write audit-friendly matchless path:
        await db.rankedRating.update({
          where: { playerId },
          data: {
            ratingPoints: initial,
            league,
            // Do not touch highestRatingPoints / highestLeague (lifetime).
          },
        });
        // Create a placeholder competitive run for ledger uniqueness.
        const run = await db.competitiveRun.create({
          data: {
            playerId,
            partition: `season-reset:${season.id}`,
            config: { mode_id: 'season_reset', season_id: season.id },
            seed: resetEventId.replace(/[^a-f0-9]/gi, '').padEnd(32, '0').slice(0, 32),
            issuedAt: new Date(),
            expiresAt: new Date(),
            status: 'SYSTEM',
          },
        });
        await db.rankedRatingEvent.create({
          data: {
            playerId,
            competitiveRunId: run.id,
            seasonId: season.id,
            previousRating: lifetime.ratingPoints,
            ratingDelta: initial - lifetime.ratingPoints,
            newRating: initial,
            previousLeague: lifetime.league,
            newLeague: league,
            formulaVersion: SEASON_RESET.version,
            eventKind: 'season_reset',
            score: 0,
            correctAnswers: 0,
            incorrectAnswers: 0,
            timeoutCount: 0,
            averageReactionMs: null,
          },
        });
      }
    } else if (season.seasonNumber === 1 && season.status === ACTIVE) {
      // Align live rating with carried-over season start (already same values).
      await db.rankedRating.update({
        where: { playerId },
        data: { ratingPoints: initial, league },
      });
    }

    return created;
  }

  private async findActiveOrFinalizing() {
    return this.db.competitiveSeason.findFirst({
      where: { status: { in: [ACTIVE, FINALIZING] } },
      orderBy: { startsAt: 'desc' },
    });
  }

  private async mustSeason(id: string) {
    const season = await this.db.competitiveSeason.findUnique({ where: { id: this.uuid(id) } });
    if (!season) throw new ApiError(404, 'UNKNOWN_SEASON', 'The requested season was not found.');
    return season;
  }

  private uuid(id: string) {
    if (!UUID_RE.test(id)) throw new ApiError(404, 'UNKNOWN_SEASON', 'The requested season was not found.');
    return id;
  }

  private publicSeason(season: {
    id: string; seasonNumber: number; code: string; nameKey: string; titleKey: string;
    descriptionKey: string; themeConfig: unknown; startsAt: Date; endsAt: Date;
    rulesetVersion: number; status: string; rewardPolicyVersion: number; resetConfigVersion: number;
  }) {
    const now = Date.now();
    const remainingMs = Math.max(0, season.endsAt.getTime() - now);
    return {
      id: season.id,
      season_number: season.seasonNumber,
      code: season.code,
      name_key: season.nameKey,
      title_key: season.titleKey,
      description_key: season.descriptionKey,
      theme: season.themeConfig,
      starts_at: season.startsAt.toISOString(),
      ends_at: season.endsAt.toISOString(),
      status: season.status === 'UPCOMING' ? SCHEDULED : season.status,
      ruleset_version: season.rulesetVersion,
      reward_config_version: season.rewardPolicyVersion,
      reset_config_version: season.resetConfigVersion,
      remaining_ms: season.status === ACTIVE ? remainingMs : null,
      server_time: new Date().toISOString(),
    };
  }

  private publicReward(reward: {
    status: string; finalLeague: string | null; finalRating: number | null;
    scAmount: number; cosmetics: unknown; grantedAt: Date | null;
    acknowledgedAt: Date | null; claimedAt: Date | null; entitlementId: string;
    failureReason: string | null;
  }) {
    return {
      status: reward.status,
      final_league: reward.finalLeague,
      final_rating: reward.finalRating,
      sc_amount: reward.scAmount,
      cosmetics: reward.cosmetics,
      entitlement_id: reward.entitlementId,
      granted_at: reward.grantedAt?.toISOString() ?? null,
      acknowledged_at: reward.acknowledgedAt?.toISOString() ?? null,
      claimed_at: reward.claimedAt?.toISOString() ?? null,
      failure_reason: reward.failureReason,
    };
  }

  private rewardPreview(seasonCode: string, season?: { rulesConfig?: unknown } | null) {
    const rules = rulesFor(season);
    return Object.entries(rules.byLeague).map(([league]) => {
      const reward = rewardForLeague(league, seasonCode, rules);
      return { league, sc: reward.sc, cosmetics: reward.cosmetics };
    });
  }

  private estimateReward(
    season: { code: string; rulesConfig?: unknown },
    rating: { currentLeague: string; verifiedMatches: number },
  ) {
    const rules = rulesFor(season);
    const eligible = rating.verifiedMatches >= rules.minVerifiedMatches;
    const reward = rewardForLeague(rating.currentLeague, season.code, rules);
    return {
      eligible,
      matches_remaining: Math.max(0, rules.minVerifiedMatches - rating.verifiedMatches),
      league: rating.currentLeague,
      sc: eligible ? reward.sc : 0,
      cosmetics: eligible ? reward.cosmetics : [],
    };
  }

  private async playerRanks(seasonId: string, playerId: string) {
    const row = await this.db.seasonPlayerRating.findUnique({
      where: { seasonId_playerId: { seasonId, playerId } },
    });
    if (!row || row.verifiedMatches <= 0) {
      return { global: null, country: null, friends: null };
    }
    if (row.globalRank != null) {
      return { global: row.globalRank, country: row.countryRank, friends: null };
    }
    const ranks = await this.computeRanksTx(this.db, seasonId, playerId, row.currentRating);
    const friends = await this.friendsRank(seasonId, playerId, row.currentRating);
    return { global: ranks.global, country: ranks.country, friends };
  }

  private async computeRanksTx(
    db: Prisma.TransactionClient | PrismaService,
    seasonId: string,
    playerId: string,
    rating: number,
  ) {
    const player = await db.player.findUnique({
      where: { id: playerId },
      include: { profile: true },
    });
    const global = await db.seasonPlayerRating.count({
      where: {
        seasonId,
        verifiedMatches: { gt: 0 },
        OR: [
          { currentRating: { gt: rating } },
          { currentRating: rating, playerId: { lt: playerId } },
        ],
      },
    }) + 1;
    let country: number | null = null;
    if (player?.profile?.country) {
      country = await db.$queryRaw<Array<{ count: bigint }>>(Prisma.sql`
        SELECT COUNT(*)::bigint AS count FROM "SeasonPlayerRating" r
        JOIN "PlayerProfile" p ON p."playerId" = r."playerId"
        WHERE r."seasonId" = ${seasonId}::uuid AND r."verifiedMatches" > 0
          AND p."country" = ${player.profile.country}
          AND (r."currentRating" > ${rating}
            OR (r."currentRating" = ${rating} AND r."playerId" < ${playerId}::uuid))
      `).then((rows) => Number(rows[0]?.count ?? 0) + 1);
    }
    return { global, country };
  }

  private async friendsRank(seasonId: string, playerId: string, rating: number) {
    const rows = await this.db.$queryRaw<Array<{ count: bigint }>>(Prisma.sql`
      SELECT COUNT(*)::bigint AS count FROM "SeasonPlayerRating" r
      WHERE r."seasonId" = ${seasonId}::uuid AND r."verifiedMatches" > 0
        AND (r."playerId" = ${playerId}::uuid OR EXISTS (
          SELECT 1 FROM "Friendship" f WHERE
            (f."lowId" = ${playerId}::uuid AND f."highId" = r."playerId") OR
            (f."highId" = ${playerId}::uuid AND f."lowId" = r."playerId")
        ))
        AND (r."currentRating" > ${rating}
          OR (r."currentRating" = ${rating} AND r."playerId" < ${playerId}::uuid))
    `);
    return Number(rows[0]?.count ?? 0) + 1;
  }

  private async notifySeasonStarted(seasonId: string) {
    const players = await this.db.rankedRating.findMany({
      select: { playerId: true },
      take: 5000,
      orderBy: { playerId: 'asc' },
    });
    await this.fanoutPush(players.map((row) => row.playerId), 'SEASON_STARTED', `season_started:${seasonId}`, {
      season_id: seasonId,
    });
  }

  /** Once per season when within 24h of endsAt (deduped via push outbox unique key). */
  private async notifySeasonEndingSoon(now: Date) {
    const horizon = new Date(now.getTime() + 24 * 3600_000);
    const seasons = await this.db.competitiveSeason.findMany({
      where: { status: ACTIVE, endsAt: { gt: now, lte: horizon } },
      take: 3,
    });
    for (const season of seasons) {
      const players = await this.db.seasonPlayerRating.findMany({
        where: { seasonId: season.id },
        select: { playerId: true },
        take: 5000,
      });
      await this.fanoutPush(
        players.map((row) => row.playerId),
        'SEASON_ENDING',
        `season_ending:${season.id}`,
        { season_id: season.id },
      );
    }
  }

  private async notifySeasonCompleted(seasonId: string) {
    const players = await this.db.seasonPlayerRating.findMany({
      where: { seasonId, verifiedMatches: { gt: 0 } },
      select: { playerId: true },
      take: 5000,
    });
    await this.fanoutPush(
      players.map((row) => row.playerId),
      'SEASON_COMPLETED',
      `season_completed:${seasonId}`,
      { season_id: seasonId },
    );
  }

  private async fanoutPush(
    playerIds: string[],
    kind: string,
    dedupeKey: string,
    payload: Prisma.InputJsonValue,
  ) {
    for (let i = 0; i < playerIds.length; i += BATCH) {
      const slice = playerIds.slice(i, i + BATCH);
      await this.db.socialNotification.createMany({
        data: slice.map((playerId) => ({
          playerId,
          kind,
          dedupeKey,
          payload,
        })),
        skipDuplicates: true,
      });
      await this.db.pushOutbox.createMany({
        data: slice.map((playerId) => ({
          playerId,
          kind,
          dedupeKey,
          payload,
          status: 'PENDING',
          availableAt: new Date(),
        })),
        skipDuplicates: true,
      });
    }
  }

  private async audit(playerId: string | null, action: string, detail: Record<string, unknown>) {
    if (!playerId) return;
    const suffix = typeof detail.season_id === 'string' ? `:${detail.season_id.slice(0, 8)}` : '';
    await this.db.auditLog.create({
      data: { playerId, action: `${action}${suffix}`.slice(0, 64) },
    }).catch(() => undefined);
  }
}
