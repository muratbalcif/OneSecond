import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { ApiError } from '../common/http';
import { Evidence } from '../competitive-runs/rules';
import { ABANDON_PENALTY_RP } from '../competitive-runs/catalog';
import {
  computeRatingDelta, FORMULA_VERSION, leagueFor, LEAGUES, MatchStats,
  progressTowardNext, RANKED_DURATION_MS, rankedRuleset,
} from './leagues';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import { SeasonsService } from '../seasons/seasons.service';

export interface RatingReceipt {
  previous_rating: number;
  rating_delta: number;
  current_rating: number;
  previous_league: string;
  current_league: string;
  promoted: boolean;
  demoted: boolean;
  formula_version: number;
  season_id: string | null;
  stats: MatchStats;
}

@Injectable()
export class RankedRatingService {
  constructor(
    private readonly db: PrismaService,
    private readonly config: Config,
    private readonly leaderboards: LeaderboardService,
    private readonly seasons: SeasonsService,
  ) {}

  async profile(playerId: string) {
    this.config.require('FEATURE_RANKED_PLAY');
    const rating = await this.ensureRating(playerId);
    const progress = progressTowardNext(rating.ratingPoints);
    const avgReaction = rating.totalReactionSamples > 0
      ? Math.round(Number(rating.totalReactionMs) / rating.totalReactionSamples)
      : null;
    const accuracy = rating.totalCorrectAnswers + rating.totalIncorrectAnswers + rating.totalTimeouts > 0
      ? rating.totalCorrectAnswers
        / (rating.totalCorrectAnswers + rating.totalIncorrectAnswers + rating.totalTimeouts)
      : 0;
    return {
      rating_points: rating.ratingPoints,
      league: rating.league,
      highest_rating_points: rating.highestRatingPoints,
      highest_league: rating.highestLeague,
      total_matches: rating.totalMatches,
      best_score: rating.bestScore,
      average_accuracy: Math.round(accuracy * 1000) / 1000,
      average_reaction_ms: avgReaction,
      next_league: progress.next?.id ?? null,
      next_league_min_rp: progress.next?.min_rp ?? null,
      progress_earned: progress.earned,
      progress_required: progress.required,
      leagues: LEAGUES.map((entry) => ({
        id: entry.id, name_key: entry.name_key, min_rp: entry.min_rp, max_rp: entry.max_rp,
      })),
      formula_version: FORMULA_VERSION,
      ruleset: rankedRuleset(),
    };
  }

  async history(playerId: string, cursor?: string) {
    this.config.require('FEATURE_RANKED_PLAY');
    const take = 21;
    const rows = await this.db.rankedRatingEvent.findMany({
      where: { playerId, ...(cursor ? { createdAt: { lt: new Date(cursor) } } : {}) },
      orderBy: { createdAt: 'desc' },
      take,
    });
    const items = rows.slice(0, 20).map((row) => ({
      id: row.id,
      competitive_run_id: row.competitiveRunId,
      event_kind: row.eventKind,
      season_id: row.seasonId,
      previous_rating: row.previousRating,
      rating_delta: row.ratingDelta,
      new_rating: row.newRating,
      previous_league: row.previousLeague,
      new_league: row.newLeague,
      score: row.score,
      correct_answers: row.correctAnswers,
      incorrect_answers: row.incorrectAnswers,
      timeout_count: row.timeoutCount,
      average_reaction_ms: row.averageReactionMs,
      created_at: row.createdAt,
    }));
    const last = items[items.length - 1];
    return {
      items,
      next_cursor: rows.length > 20 && last ? last.created_at.toISOString() : null,
    };
  }

  leagues() {
    this.config.require('FEATURE_RANKED_PLAY');
    return { formula_version: FORMULA_VERSION, leagues: LEAGUES.map((entry) => ({
      id: entry.id, name_key: entry.name_key, min_rp: entry.min_rp, max_rp: entry.max_rp,
    })) };
  }

  ruleset() {
    this.config.require('FEATURE_RANKED_PLAY');
    return rankedRuleset();
  }

  summarize(rounds: Evidence[], durationMs: number): MatchStats {
    let correct = 0;
    let incorrect = 0;
    let timeouts = 0;
    let reactionSum = 0;
    let reactionCount = 0;
    for (const round of rounds) {
      if (round.outcome === 'success') {
        correct += 1;
        if (round.inputs[0]) {
          reactionSum += round.inputs[0].at_ms;
          reactionCount += 1;
        }
      } else if (!round.inputs.length) {
        timeouts += 1;
      } else {
        incorrect += 1;
      }
    }
    const total = correct + incorrect + timeouts;
    return {
      correct,
      incorrect,
      timeouts,
      average_reaction_ms: reactionCount > 0 ? Math.round(reactionSum / reactionCount) : null,
      reaction_sum_ms: reactionSum,
      reaction_samples: reactionCount,
      accuracy: total > 0 ? correct / total : 0,
      duration_ms: durationMs,
    };
  }

  async applyAcceptedMatch(
    db: Prisma.TransactionClient,
    playerId: string,
    runId: string,
    score: number,
    rounds: Evidence[],
    durationMs: number = RANKED_DURATION_MS,
    seasonId: string | null = null,
  ): Promise<RatingReceipt> {
    const existing = await db.rankedRatingEvent.findUnique({ where: { competitiveRunId: runId } });
    if (existing) {
      return {
        previous_rating: existing.previousRating,
        rating_delta: existing.ratingDelta,
        current_rating: existing.newRating,
        previous_league: existing.previousLeague,
        current_league: existing.newLeague,
        promoted: existing.newLeague !== existing.previousLeague
          && leagueFor(existing.newRating).min_rp > leagueFor(existing.previousRating).min_rp,
        demoted: existing.newLeague !== existing.previousLeague
          && leagueFor(existing.newRating).min_rp < leagueFor(existing.previousRating).min_rp,
        formula_version: existing.formulaVersion,
        season_id: existing.seasonId,
        stats: this.summarize(rounds, durationMs),
      };
    }

    const stats = this.summarize(rounds, durationMs);
    // Lazy soft-reset / first-season carry-over before applying match delta.
    // Completed seasons are immutable; late tickets must not grant RP into a newer season.
    if (seasonId) {
      const season = await db.competitiveSeason.findUnique({ where: { id: seasonId } });
      if (!season || ['COMPLETED', 'ARCHIVED', 'CANCELLED'].includes(season.status)) {
        await db.rankedRating.upsert({ where: { playerId }, create: { playerId }, update: {} });
        const current = await db.rankedRating.findUniqueOrThrow({ where: { playerId } });
        await db.rankedRatingEvent.create({
          data: {
            playerId,
            competitiveRunId: runId,
            seasonId,
            previousRating: current.ratingPoints,
            ratingDelta: 0,
            newRating: current.ratingPoints,
            previousLeague: current.league,
            newLeague: current.league,
            formulaVersion: FORMULA_VERSION,
            eventKind: 'season_closed',
            score,
            correctAnswers: stats.correct,
            incorrectAnswers: stats.incorrect,
            timeoutCount: stats.timeouts,
            averageReactionMs: stats.average_reaction_ms,
          },
        });
        return {
          previous_rating: current.ratingPoints,
          rating_delta: 0,
          current_rating: current.ratingPoints,
          previous_league: current.league,
          current_league: current.league,
          promoted: false,
          demoted: false,
          formula_version: FORMULA_VERSION,
          season_id: seasonId,
          stats,
        };
      }
      if (season.status === 'ACTIVE' || season.status === 'FINALIZING') {
        await this.seasons.ensurePlayerRatingTx(db, season, playerId);
      } else {
        seasonId = null;
      }
    }
    await db.rankedRating.upsert({
      where: { playerId },
      create: { playerId },
      update: {},
    });
    const current = await db.rankedRating.findUniqueOrThrow({ where: { playerId } });
    const computed = computeRatingDelta(stats, current.ratingPoints);
    const highest = Math.max(current.highestRatingPoints, computed.new_rating);
    const highestLeague = leagueFor(highest).id;

    await db.rankedRating.update({
      where: { playerId },
      data: {
        ratingPoints: computed.new_rating,
        league: computed.new_league,
        highestRatingPoints: highest,
        highestLeague,
        totalMatches: { increment: 1 },
        totalCorrectAnswers: { increment: stats.correct },
        totalIncorrectAnswers: { increment: stats.incorrect },
        totalTimeouts: { increment: stats.timeouts },
        totalReactionMs: stats.reaction_samples > 0
          ? { increment: BigInt(stats.reaction_sum_ms) }
          : undefined,
        totalReactionSamples: stats.reaction_samples > 0
          ? { increment: stats.reaction_samples }
          : undefined,
        bestScore: Math.max(current.bestScore, score),
      },
    });

    await db.rankedRatingEvent.create({
      data: {
        playerId,
        competitiveRunId: runId,
        seasonId,
        previousRating: current.ratingPoints,
        ratingDelta: computed.delta,
        newRating: computed.new_rating,
        previousLeague: computed.previous_league,
        newLeague: computed.new_league,
        formulaVersion: computed.formula_version,
        eventKind: 'match',
        score,
        correctAnswers: stats.correct,
        incorrectAnswers: stats.incorrect,
        timeoutCount: stats.timeouts,
        averageReactionMs: stats.average_reaction_ms,
      },
    });

    await this.seasons.applySeasonMatch(
      db, playerId, seasonId, computed.new_rating, computed.new_league,
    );

    if (leagueFor(computed.new_rating).min_rp > leagueFor(current.ratingPoints).min_rp) {
      // OS-40: one promotion notice per league per season, committed with the rating change.
      const { raiseNotification } = await import('../notifications/outbox');
      await raiseNotification(db, playerId, 'RANK_PROMOTION', `rank_promotion:${seasonId ?? 'none'}:${computed.new_league}`, {
        league_id: computed.new_league,
      });
    }

    return {
      previous_rating: current.ratingPoints,
      rating_delta: computed.delta,
      current_rating: computed.new_rating,
      previous_league: computed.previous_league,
      current_league: computed.new_league,
      promoted: computed.new_league !== computed.previous_league
        && leagueFor(computed.new_rating).min_rp > leagueFor(current.ratingPoints).min_rp,
      demoted: computed.new_league !== computed.previous_league
        && leagueFor(computed.new_rating).min_rp < leagueFor(current.ratingPoints).min_rp,
      formula_version: computed.formula_version,
      season_id: seasonId,
      stats,
    };
  }

  async applyAbandonPenalty(
    db: Prisma.TransactionClient,
    playerId: string,
    runId: string,
    seasonId: string | null = null,
  ): Promise<RatingReceipt> {
    const existing = await db.rankedRatingEvent.findUnique({ where: { competitiveRunId: runId } });
    if (existing) {
      return {
        previous_rating: existing.previousRating,
        rating_delta: existing.ratingDelta,
        current_rating: existing.newRating,
        previous_league: existing.previousLeague,
        current_league: existing.newLeague,
        promoted: false,
        demoted: existing.newLeague !== existing.previousLeague,
        formula_version: existing.formulaVersion,
        season_id: existing.seasonId,
        stats: {
          correct: 0, incorrect: 0, timeouts: 0, average_reaction_ms: null,
          reaction_sum_ms: 0, reaction_samples: 0, accuracy: 0, duration_ms: RANKED_DURATION_MS,
        },
      };
    }
    if (seasonId) {
      const season = await db.competitiveSeason.findUnique({ where: { id: seasonId } });
      if (season?.status === 'ACTIVE') {
        await this.seasons.ensurePlayerRatingTx(db, season, playerId);
      } else {
        seasonId = null;
      }
    }
    await db.rankedRating.upsert({ where: { playerId }, create: { playerId }, update: {} });
    const current = await db.rankedRating.findUniqueOrThrow({ where: { playerId } });
    const newRating = Math.max(0, current.ratingPoints - ABANDON_PENALTY_RP);
    const delta = newRating - current.ratingPoints;
    const previousLeague = current.league;
    const nextLeague = leagueFor(newRating).id;
    await db.rankedRating.update({
      where: { playerId },
      data: { ratingPoints: newRating, league: nextLeague },
    });
    await db.rankedRatingEvent.create({
      data: {
        playerId,
        competitiveRunId: runId,
        seasonId,
        previousRating: current.ratingPoints,
        ratingDelta: delta,
        newRating,
        previousLeague,
        newLeague: nextLeague,
        formulaVersion: FORMULA_VERSION,
        eventKind: 'abandon',
        score: 0,
        correctAnswers: 0,
        incorrectAnswers: 0,
        timeoutCount: 0,
        averageReactionMs: null,
      },
    });
    await this.seasons.applySeasonAbandon(db, playerId, seasonId, newRating, nextLeague);
    return {
      previous_rating: current.ratingPoints,
      rating_delta: delta,
      current_rating: newRating,
      previous_league: previousLeague,
      current_league: nextLeague,
      promoted: false,
      demoted: nextLeague !== previousLeague,
      formula_version: FORMULA_VERSION,
      season_id: seasonId,
      stats: {
        correct: 0, incorrect: 0, timeouts: 0, average_reaction_ms: null,
        reaction_sum_ms: 0, reaction_samples: 0, accuracy: 0, duration_ms: RANKED_DURATION_MS,
      },
    };
  }

  async invalidateRpBoards(seasonId?: string | null): Promise<void> {
    await this.leaderboards.invalidatePartition('ranked-rp');
    if (seasonId) await this.leaderboards.invalidatePartition(`season-rp:${seasonId}`);
  }

  private async ensureRating(playerId: string) {
    return this.db.rankedRating.upsert({
      where: { playerId },
      create: { playerId },
      update: {},
    });
  }
}

export function requireRankedFeature(config: Config) {
  if (!config.enabled('FEATURE_RANKED_PLAY')) {
    throw new ApiError(403, 'FEATURE_DISABLED', 'Ranked Play is not available.');
  }
}
