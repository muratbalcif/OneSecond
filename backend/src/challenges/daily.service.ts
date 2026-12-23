import { Injectable, Optional } from '@nestjs/common';
import { LiveConfigService } from '../admin/live-config.service';
import { economyPolicy } from '../admin/live-config';
import { Prisma } from '@prisma/client';
import { Config } from '../config/config';
import { PrismaService } from '../common/prisma.service';
import { ApiError } from '../common/http';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import {
  DAILY_CATALOG_VERSION, DAILY_SESSION_DURATION_MS, dailyId, dailySeed, previousUtcDate,
  rankedChallenge, utcDateString,
} from '../competitive-runs/rules';
import { catalogGames, rankedRulesetPublic } from '../competitive-runs/catalog';
import { milestonesReached, nextMilestone } from './daily-rewards';

@Injectable()
export class DailyChallengeService {
  constructor(
    private readonly db: PrismaService,
    private readonly config: Config,
    private readonly leaderboards: LeaderboardService,
    @Optional() private readonly live?: LiveConfigService,
  ) {}

  private economy() {
    return economyPolicy(this.live?.current('economy').payload ?? {}, this.config);
  }

  /** Idempotent lazy generation — unique on utcDate prevents multi-instance races. */
  async ensureToday(now = new Date()) {
    this.config.require('FEATURE_ONLINE_DAILY_CHALLENGES');
    const utcDate = utcDateString(now);
    const challengeId = dailyId(now, DAILY_SESSION_DURATION_MS);
    const seed = dailySeed(challengeId);
    try {
      await this.db.onlineDailyChallenge.create({
        data: {
          utcDate, challengeId, seed,
          rulesetVersion: DAILY_CATALOG_VERSION,
          durationMs: DAILY_SESSION_DURATION_MS,
          status: 'ACTIVE',
        },
      });
    } catch (error: unknown) {
      if (!(error instanceof Prisma.PrismaClientKnownRequestError) || error.code !== 'P2002') throw error;
    }
    // Archive yesterday lazily.
    const yesterday = previousUtcDate(utcDate);
    await this.db.onlineDailyChallenge.updateMany({
      where: { utcDate: yesterday, status: 'ACTIVE' },
      data: { status: 'ARCHIVED' },
    });
    const row = await this.db.onlineDailyChallenge.findUniqueOrThrow({ where: { utcDate } });
    return this.publicManifest(row, now);
  }

  async byChallengeId(challengeId: string, now = new Date()) {
    this.config.require('FEATURE_ONLINE_DAILY_CHALLENGES');
    const pieces = challengeId.split(':');
    if (pieces.length !== 5 || pieces[0] !== 'ranked-daily' || pieces[2] !== 'v2'
      || pieces[3] !== String(DAILY_SESSION_DURATION_MS) || pieces[4] !== 'one_handed'
      || !/^\d{4}-\d{2}-\d{2}$/.test(pieces[1] ?? '')) {
      throw new ApiError(404, 'CHALLENGE_NOT_FOUND', 'The requested challenge was not found.');
    }
    const utcDate = pieces[1]!;
    if (utcDate > utcDateString(now)) {
      throw new ApiError(404, 'CHALLENGE_NOT_FOUND', 'The requested challenge was not found.');
    }
    if (utcDate === utcDateString(now)) return this.ensureToday(now);
    let row = await this.db.onlineDailyChallenge.findUnique({ where: { utcDate } });
    if (!row) {
      const seed = dailySeed(challengeId);
      try {
        row = await this.db.onlineDailyChallenge.create({
          data: {
            utcDate, challengeId, seed,
            rulesetVersion: DAILY_CATALOG_VERSION,
            durationMs: DAILY_SESSION_DURATION_MS,
            status: 'ARCHIVED',
          },
        });
      } catch (error: unknown) {
        if (!(error instanceof Prisma.PrismaClientKnownRequestError) || error.code !== 'P2002') throw error;
        row = await this.db.onlineDailyChallenge.findUniqueOrThrow({ where: { utcDate } });
      }
    }
    if (row.challengeId !== challengeId) {
      throw new ApiError(404, 'CHALLENGE_NOT_FOUND', 'The requested challenge was not found.');
    }
    return this.publicManifest(row, now);
  }

  async me(playerId: string, now = new Date()) {
    const manifest = await this.ensureToday(now);
    const utcDate = manifest.utc_date;
    const [completion, attempt, streak, participants] = await Promise.all([
      this.db.dailyCompetitionCompletion.findUnique({ where: { playerId_utcDate: { playerId, utcDate } } }),
      this.db.onlineDailyAttempt.findUnique({ where: { playerId_utcDate: { playerId, utcDate } } }),
      this.db.onlineDailyStreak.findUnique({ where: { playerId } }),
      this.db.dailyCompetitionCompletion.count({ where: { utcDate } }),
    ]);
    const current = streak?.currentStreak ?? 0;
    const participation = this.participationStatus(completion, attempt);
    return {
      ...manifest,
      participation_status: participation,
      official_attempt_available: participation === 'NOT_STARTED' || participation === 'EXPIRED',
      completed: completion != null,
      verified_score: completion?.score ?? null,
      correct_answers: completion?.correctAnswers ?? null,
      streak: {
        current: current,
        longest: streak?.longestStreak ?? 0,
        last_completed_challenge: streak?.lastUtcDate ?? null,
        next_milestone: nextMilestone(current, this.economy().streak_milestones),
      },
      rewards: {
        completion_sc: this.economy().daily_completion_sc,
        milestones: this.economy().streak_milestones.map((entry) => ({
          streak: entry.streak, sc: entry.sc,
        })),
      },
      participant_count: participants,
      server_time: now.toISOString(),
    };
  }

  async history(playerId: string, cursor?: string) {
    this.config.require('FEATURE_ONLINE_DAILY_CHALLENGES');
    const take = 21;
    const rows = await this.db.dailyCompetitionCompletion.findMany({
      where: { playerId, ...(cursor ? { utcDate: { lt: cursor } } : {}) },
      orderBy: { utcDate: 'desc' },
      take,
    });
    const items = rows.slice(0, 20).map((row) => ({
      utc_date: row.utcDate,
      challenge_id: row.challengeId,
      score: row.score,
      correct_answers: row.correctAnswers,
      completed_at: row.completedAt,
    }));
    return {
      items,
      next_cursor: rows.length > 20 ? items[items.length - 1]?.utc_date ?? null : null,
      server_time: new Date().toISOString(),
    };
  }

  async applyOfficialRewards(
    db: Prisma.TransactionClient,
    playerId: string,
    utcDate: string,
    challengeId: string,
    runId: string,
    score: number,
    stats: {
      correct: number; incorrect: number; timeouts: number; average_reaction_ms: number | null;
    },
  ) {
    const completed = await db.dailyCompetitionCompletion.createMany({
      data: {
        playerId, utcDate, challengeId, runId, score,
        correctAnswers: stats.correct,
        incorrectAnswers: stats.incorrect,
        timeoutCount: stats.timeouts,
        averageReactionMs: stats.average_reaction_ms,
      },
      skipDuplicates: true,
    });
    const first = completed.count > 0;
    if (!first) {
      return {
        first_daily_completion: false,
        rewards: { completion_sc: 0, milestone_sc: 0, total_sc: 0, milestones_claimed: [] as number[] },
        streak: await db.onlineDailyStreak.findUnique({ where: { playerId } }),
      };
    }

    await db.onlineDailyAttempt.upsert({
      where: { playerId_utcDate: { playerId, utcDate } },
      create: { playerId, utcDate, runId, status: 'COMPLETED' },
      update: { runId, status: 'COMPLETED' },
    });

    const streak = await db.onlineDailyStreak.upsert({
      where: { playerId },
      create: { playerId, currentStreak: 0, longestStreak: 0 },
      update: {},
    });
    const previous = streak.currentStreak;
    let next = 1;
    if (streak.lastUtcDate === previousUtcDate(utcDate)) next = streak.currentStreak + 1;
    else if (streak.lastUtcDate === utcDate) next = streak.currentStreak;
    const longest = Math.max(streak.longestStreak, next);
    const updated = await db.onlineDailyStreak.update({
      where: { playerId },
      data: { currentStreak: next, longestStreak: longest, lastUtcDate: utcDate },
    });

    await db.currencyWallet.upsert({ where: { playerId }, create: { playerId, balance: 0 }, update: {} });
    await db.$queryRaw`SELECT "playerId" FROM "CurrencyWallet" WHERE "playerId" = ${playerId}::uuid FOR UPDATE`;

    const economy = this.economy();
    const completionSc = economy.daily_completion_sc;
    let totalSc = 0;
    const completionLedger = `daily:${utcDate}:completion`;
    const existingCompletion = await db.currencyTransaction.findUnique({
      where: { playerId_id: { playerId, id: completionLedger } },
    });
    if (!existingCompletion) {
      await db.currencyTransaction.create({
        data: {
          playerId, id: completionLedger, transactionType: 'EARN', amount: completionSc,
          sourceType: 'online_daily_completion', sourceId: challengeId,
          synchronizationStatus: 'SERVER_CONFIRMED',
        },
      });
      await db.currencyWallet.update({
        where: { playerId },
        data: { balance: { increment: completionSc }, revision: { increment: 1 } },
      });
      totalSc += completionSc;
    }

    const claimed: number[] = [];
    let milestoneSc = 0;
    for (const milestone of milestonesReached(previous, next, economy.streak_milestones)) {
      const ledgerId = `daily:milestone:${milestone.claim_id}`;
      const exists = await db.currencyTransaction.findUnique({
        where: { playerId_id: { playerId, id: ledgerId } },
      });
      if (exists) continue;
      await db.currencyTransaction.create({
        data: {
          playerId, id: ledgerId, transactionType: 'EARN', amount: milestone.sc,
          sourceType: 'online_daily_streak', sourceId: `${utcDate}:${milestone.streak}`,
          synchronizationStatus: 'SERVER_CONFIRMED',
        },
      });
      await db.currencyWallet.update({
        where: { playerId },
        data: { balance: { increment: milestone.sc }, revision: { increment: 1 } },
      });
      milestoneSc += milestone.sc;
      totalSc += milestone.sc;
      claimed.push(milestone.streak);
    }

    return {
      first_daily_completion: true,
      rewards: {
        completion_sc: existingCompletion ? 0 : completionSc,
        milestone_sc: milestoneSc,
        total_sc: totalSc,
        milestones_claimed: claimed,
      },
      streak: updated,
    };
  }

  private participationStatus(
    completion: { utcDate: string } | null,
    attempt: { status: string } | null,
  ): string {
    if (completion) return 'VERIFIED';
    if (!attempt || attempt.status === 'RELEASED') return 'NOT_STARTED';
    switch (attempt.status) {
      case 'RESERVED': return 'NOT_STARTED';
      case 'STARTED': return 'IN_PROGRESS';
      case 'COMPLETED': return 'VERIFIED';
      case 'ABANDONED': return 'ABANDONED';
      case 'EXPIRED': return 'EXPIRED';
      default: return 'NOT_STARTED';
    }
  }

  private publicManifest(row: {
    utcDate: string; challengeId: string; seed: string; rulesetVersion: number; durationMs: number; status: string;
  }, now: Date) {
    const starts = new Date(`${row.utcDate}T00:00:00Z`);
    const ends = new Date(starts.getTime() + 86_400_000);
    let status = row.status;
    if (row.utcDate === utcDateString(now) && now < ends) status = 'ACTIVE';
    else if (now < starts) status = 'UPCOMING';
    else if (row.status !== 'ARCHIVED') status = 'COMPLETED';
    return {
      challenge_id: row.challengeId,
      utc_date: row.utcDate,
      status,
      ruleset_version: row.rulesetVersion,
      generator_version: row.rulesetVersion,
      duration_ms: row.durationMs,
      capability_partition: 'one_handed',
      assistance_partition: 'standard',
      seed: row.seed,
      starts_at: starts.toISOString(),
      ends_at: ends.toISOString(),
      next_reset_at: ends.toISOString(),
      server_time: now.toISOString(),
      round_count: 10,
      catalog: rankedRulesetPublic(this.config.gameCatalog()),
      rounds: Array.from({ length: 10 }, (_, index) => rankedChallenge(row.seed, index + 1, catalogGames(this.config.gameCatalog()))),
      rewards: { completion_sc: this.economy().daily_completion_sc },
    };
  }
}
