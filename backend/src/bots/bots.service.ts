import { Injectable, Logger, type OnModuleDestroy, type OnModuleInit } from '@nestjs/common';
import { createHash, randomUUID } from 'node:crypto';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { Config } from '../config/config';
import {
  BOT_ACTIVITY, BOT_AVATARS, BOT_MODES, BOT_PLAY_STYLES, BOT_REGIONS,
  BOT_SKILL_QUOTA, BOT_USERNAMES, type BotSkill,
} from './bot-names';
import {
  partitionsForModes, periodKeys, rngFromSeed, sampleRating, sampleScore,
} from './bot-scoring';

export interface BotBoardRow {
  public_code: string;
  display_name: string;
  avatar_id: string;
  country: string;
  level: number;
  score: number;
  is_bot: true;
}

@Injectable()
export class BotsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(BotsService.name);
  private timer?: ReturnType<typeof setInterval>;
  private lastMaintenance = 0;
  private running?: Promise<void>;

  constructor(
    private readonly db: PrismaService,
    private readonly config: Config,
    private readonly redis: RedisService,
  ) {}

  onModuleInit(): void {
    if (!this.config.flags.FEATURE_BOT_PLAYERS) return;
    const intervalMs = 60_000;
    const tick = () => {
      if (this.running) return;
      this.running = this.tick()
        .catch((error) => this.logger.warn({ event: 'bot_tick_failed', error: String(error) }))
        .finally(() => { this.running = undefined; });
    };
    this.timer = setInterval(tick, intervalMs);
    this.timer.unref();
    tick();
  }

  async onModuleDestroy(): Promise<void> {
    if (this.timer) clearInterval(this.timer);
    await this.running;
  }

  async ensureSeeded(forceCount?: number): Promise<{ created: number; total: number }> {
    if (!this.config.enabled('FEATURE_BOT_PLAYERS') && forceCount === undefined) {
      return { created: 0, total: await this.db.botPlayer.count() };
    }
    const target = forceCount ?? this.config.botPolicy?.target ?? this.config.botPlayerCount;
    const existing = await this.db.botPlayer.count({where:{retiredAt:null}});
    if (existing >= target) {
      return { created: 0, total: existing };
    }
    if (!await this.acquireLock('os:bot:population', 900)) return { created: 0, total: existing };
    const taken = new Set<string>();
    for (const bot of await this.db.botPlayer.findMany({ select: { username: true } })) {
      taken.add(bot.username.toLowerCase());
    }

    const skills = this.expandSkills(target);
    const created: string[] = [];
    for (let index = existing; index < target; index += 1) {
      const username = this.pickUsername(index, taken);
      taken.add(username.toLowerCase());
      const skill = skills[index] ?? 'BEGINNER';
      const rng = rngFromSeed(`bot-seed:${username}`);
      const id = randomUUID();
      const publicCode = this.publicCodeFor(id);
      await this.db.botPlayer.create({
        data: {
          id,
          publicCode,
          username,
          avatarId: this.pick(BOT_AVATARS, index),
          regionCode: this.pick(BOT_REGIONS, index),
          skillLevel: skill,
          playStyle: this.pick(BOT_PLAY_STYLES, index),
          activityLevel: skill === 'ELITE' || skill === 'PROFESSIONAL' ? 'HIGH'
            : skill === 'BEGINNER' ? 'LOW' : this.pick(BOT_ACTIVITY, index),
          preferredGameMode: this.pick(BOT_MODES, index),
          scoreMultiplier: 0.85 + rng() * 0.35,
          ratingPoints: sampleRating(skill, 1, rng),
          active: true,
          lastActivityAt: new Date(),
        },
      });
      created.push(id);
      await this.seedScoresForBot(id, skill, 0.85 + rng() * 0.35);
    }
    if (created.length) {
      await this.db.botActivityLog.create({
        data: { action: 'SEED', detail: { created: created.length, target } },
      });
      await this.bumpVersion();
    }
    return { created: created.length, total: await this.db.botPlayer.count() };
  }

  async listBots(limit = 100) {
    return this.db.botPlayer.findMany({
      orderBy: { createdAt: 'asc' },
      take: Math.min(500, Math.max(1, limit)),
    });
  }

  async summary() {
    const [total, active, logs] = await Promise.all([
      this.db.botPlayer.count(),
      this.db.botPlayer.count({ where: { active: true } }),
      this.db.botActivityLog.findMany({ orderBy: { createdAt: 'desc' }, take: 20 }),
    ]);
    return {
      total,
      active,
      target: this.config.botPolicy?.target ?? this.config.botPlayerCount,
      leaderboard_target: this.config.botPolicy?.leaderboard_target ?? this.config.botLeaderboardTargetSize,
      update_interval_minutes: this.config.botPolicy?.score_interval_minutes ?? this.config.botScoreUpdateIntervalMinutes,
      flags: {
        FEATURE_BOT_PLAYERS: this.config.enabled('FEATURE_BOT_PLAYERS'),
        FEATURE_BOT_LEADERBOARDS: this.config.enabled('FEATURE_BOT_LEADERBOARDS'),
        FEATURE_BOT_DYNAMIC_SCORES: this.config.enabled('FEATURE_BOT_DYNAMIC_SCORES'),
        FEATURE_BOT_AUTO_REDUCTION: this.config.enabled('FEATURE_BOT_AUTO_REDUCTION'),
        FEATURE_BOT_DUELS: this.config.enabled('FEATURE_BOT_DUELS'),
        FEATURE_BOT_SEASONS: this.config.enabled('FEATURE_BOT_SEASONS'),
      },
      recent_logs: logs,
    };
  }

  async setActive(botId: string, active: boolean, db: Prisma.TransactionClient = this.db, retire = false) {
    const bot = await db.botPlayer.update({
      where: { id: botId, ...(active ? {retiredAt:null} : {}) }, data: { active, ...(retire ? {retiredAt:new Date()} : {}) },
    });
    await db.botActivityLog.create({ data: { botId, action: retire ? 'RETIRE' : active ? 'ACTIVATE' : 'DEACTIVATE', detail: {} } });
    if (db === this.db) await this.bumpVersion();
    return bot;
  }

  async invalidateBoards() {
    await this.bumpVersion();
  }

  async setSkill(botId: string, skillLevel: BotSkill) {
    const bot = await this.db.botPlayer.update({ where: { id: botId }, data: { skillLevel } });
    await this.db.botActivityLog.create({
      data: { botId, action: 'SKILL_UPDATE', detail: { skillLevel } },
    });
    return bot;
  }

  async tick(): Promise<void> {
    if (!this.config.enabled('FEATURE_BOT_PLAYERS')) return;
    if (Date.now() - this.lastMaintenance >= 60_000) {
      this.lastMaintenance = Date.now();
      await this.ensureSeeded();
    }
    if (!this.config.enabled('FEATURE_BOT_DYNAMIC_SCORES')) return;
    const interval = this.config.botPolicy?.score_interval_minutes ?? this.config.botScoreUpdateIntervalMinutes;
    const locked = await this.acquireLock('os:bot:score-tick', interval * 60);
    if (!locked) return;
    const bots = await this.db.botPlayer.findMany({ where: { active: true }, orderBy: { id: 'asc' }, take: this.config.botPolicy?.target ?? this.config.botPlayerCount });
    if (!bots.length) return;
    const batchSize = Math.max(1, Math.ceil(bots.length * 0.28));
    const start = Math.floor(Date.now() / (interval * 60_000)) % bots.length;
    const selected = Array.from({ length: batchSize }, (_, offset) => {
      const bot = bots[(start + offset) % bots.length];
      if (!bot) throw new Error('bot batch index missing');
      return bot;
    });
    const periods = periodKeys();
    const durations = [1000, 2000, 3000, 4000, 5000] as const;
    for (const bot of selected) {
      const rng = rngFromSeed(`tick:${bot.id}:${periods.daily.key}:${start}`);
      const activityChance = bot.activityLevel === 'HIGH' ? 0.9 : bot.activityLevel === 'MEDIUM' ? 0.55 : 0.28;
      if (rng() > activityChance) continue;
      const mode = rng() < 0.7 ? bot.preferredGameMode : this.pick(BOT_MODES, Math.floor(rng() * BOT_MODES.length));
      const duration = mode === 'extreme' ? 1000 : this.pick(durations, Math.floor(rng() * durations.length));
      const partition = `${mode}|${duration}||1|p1|one_handed|standard`;
      const score = sampleScore({
        skill: bot.skillLevel as BotSkill,
        modeId: mode,
        durationMs: duration,
        multiplier: bot.scoreMultiplier,
        rng,
      });
      await this.upsertPeriodScores(bot.id, partition, score, periods);
      if (this.config.enabled('FEATURE_RANKED_PLAY')) {
        const nextRp = Math.max(bot.ratingPoints, sampleRating(bot.skillLevel as BotSkill, bot.scoreMultiplier, rng));
        await this.db.botPlayer.update({
          where: { id: bot.id },
          data: { ratingPoints: nextRp, lastActivityAt: new Date() },
        });
      } else {
        await this.db.botPlayer.update({
          where: { id: bot.id },
          data: { lastActivityAt: new Date() },
        });
      }
    }
    await this.db.botActivityLog.create({
      data: { action: 'SCORE_TICK', detail: { updated: selected.length } },
    });
    await this.bumpVersion();
  }

  async boardRows(opts: {
    partition: string;
    period: string;
    country?: string;
    limit: number;
  }): Promise<BotBoardRow[]> {
    if (!this.config.enabled('FEATURE_BOT_PLAYERS') || !this.config.enabled('FEATURE_BOT_LEADERBOARDS')) {
      return [];
    }
    if (opts.limit <= 0) return [];
    const periods = periodKeys();
    const period = opts.period === 'daily' ? periods.daily
      : opts.period === 'weekly' ? periods.weekly
        : periods.allTime;
    const countryFilter = opts.country
      ? Prisma.sql`AND b."regionCode" = ${opts.country}`
      : Prisma.empty;
    const rows = await this.db.$queryRaw<Array<{
      public_code: string; username: string; avatar_id: string; country: string; score: number;
    }>>(Prisma.sql`
      SELECT b."publicCode" public_code, b."username" username, b."avatarId" avatar_id,
        b."regionCode" country, s."score" score
      FROM "BotScore" s
      JOIN "BotPlayer" b ON b."id" = s."botId"
      WHERE b."active" = true AND s."partition" = ${opts.partition}
        AND s."periodKind" = ${period.kind} AND s."periodKey" = ${period.key}
        ${countryFilter}
      ORDER BY s."score" DESC, b."publicCode" ASC
      LIMIT ${opts.limit}
    `);
    return rows.map((row) => ({
      public_code: row.public_code,
      display_name: `[Bot] ${row.username}`,
      avatar_id: row.avatar_id,
      country: row.country,
      level: 1,
      score: row.score,
      is_bot: true as const,
    }));
  }

  async rpBoardRows(opts: { country?: string; limit: number }): Promise<BotBoardRow[]> {
    if (!this.config.enabled('FEATURE_BOT_PLAYERS') || !this.config.enabled('FEATURE_BOT_LEADERBOARDS')) {
      return [];
    }
    if (opts.limit <= 0) return [];
    const rows = await this.db.botPlayer.findMany({
      where: {
        active: true,
        ...(opts.country ? { regionCode: opts.country } : {}),
      },
      orderBy: [{ ratingPoints: 'desc' }, { publicCode: 'asc' }],
      take: opts.limit,
    });
    return rows.map((row) => ({
      public_code: row.publicCode,
      display_name: `[Bot] ${row.username}`,
      avatar_id: row.avatarId,
      country: row.regionCode,
      level: 1,
      score: row.ratingPoints,
      is_bot: true as const,
    }));
  }

  visibleBotCount(realPlayerCount: number): number {
    if (!this.config.enabled('FEATURE_BOT_PLAYERS') || !this.config.enabled('FEATURE_BOT_LEADERBOARDS')) {
      return 0;
    }
    const target = Math.min(this.config.botPolicy?.target ?? 500,
      this.config.botPolicy?.leaderboard_target ?? this.config.botLeaderboardTargetSize);
    if (!this.config.enabled('FEATURE_BOT_AUTO_REDUCTION')) return target;
    return Math.max(0, target - Math.max(0, realPlayerCount));
  }

  async version(): Promise<string> {
    try {
      return `${this.config.botPolicy?.version ?? 0}:${this.config.enabled('FEATURE_BOT_PLAYERS')}:${this.config.enabled('FEATURE_BOT_LEADERBOARDS')}:${(await this.redis.client.get('os:bot:ver')) ?? '0'}`;
    } catch {
      return '0';
    }
  }

  private async seedScoresForBot(botId: string, skill: BotSkill, multiplier: number): Promise<void> {
    const periods = periodKeys();
    const bot = await this.db.botPlayer.findUniqueOrThrow({ where: { id: botId } });
    for (const part of partitionsForModes()) {
      const rng = rngFromSeed(`seed-score:${botId}:${part.partition}`);
      const score = sampleScore({
        skill,
        modeId: part.mode_id,
        durationMs: part.duration_ms,
        multiplier,
        rng,
      });
      // Preferred mode gets a slight boost so boards look lived-in.
      const preferredBoost = part.mode_id === bot.preferredGameMode ? 1.08 : 1;
      await this.upsertPeriodScores(botId, part.partition, Math.floor(score * preferredBoost), periods);
    }
  }

  private async upsertPeriodScores(
    botId: string,
    partition: string,
    score: number,
    periods: ReturnType<typeof periodKeys>,
  ): Promise<void> {
    for (const period of [periods.allTime, periods.daily, periods.weekly]) {
      const existing = await this.db.botScore.findUnique({
        where: {
          botId_partition_periodKind_periodKey: {
            botId, partition, periodKind: period.kind, periodKey: period.key,
          },
        },
      });
      if (!existing) {
        await this.db.botScore.create({
          data: {
            botId, partition, periodKind: period.kind, periodKey: period.key,
            score, personalBest: score,
          },
        });
        continue;
      }
      // All-time personal best never decreases; period windows may refresh upward.
      const nextScore = period.kind === 'all_time'
        ? Math.max(existing.score, score)
        : Math.max(existing.score, score);
      const personalBest = Math.max(existing.personalBest, score);
      if (nextScore === existing.score && personalBest === existing.personalBest) continue;
      await this.db.botScore.update({
        where: { id: existing.id },
        data: { score: nextScore, personalBest },
      });
    }
  }

  private expandSkills(total: number): BotSkill[] {
    const distribution = this.config.botPolicy?.distribution;
    if (distribution) {
      const counts = Object.keys(BOT_SKILL_QUOTA).map(skill => ({skill:skill as BotSkill,count:0}));
      return Array.from({length:total}, (_,index) => {
        const slot = counts.reduce((a,b) => ((distribution[b.skill] ?? 0) * (index+1)/100 - b.count)
          > ((distribution[a.skill] ?? 0) * (index+1)/100 - a.count) ? b : a);
        slot.count += 1;
        return slot.skill;
      });
    }
    const skills: BotSkill[] = [];
    for (const [skill, count] of Object.entries(BOT_SKILL_QUOTA) as Array<[BotSkill, number]>) {
      for (let i = 0; i < count; i += 1) skills.push(skill);
    }
    while (skills.length < total) skills.push('AMATEUR');
    return skills.slice(0, total);
  }

  private pickUsername(index: number, taken: Set<string>): string {
    const base = this.pick(BOT_USERNAMES, index);
    if (!taken.has(base.toLowerCase())) return base;
    for (let suffix = 2; suffix < 1000; suffix += 1) {
      const candidate = `${base}${suffix}`.slice(0, 24);
      if (!taken.has(candidate.toLowerCase())) return candidate;
    }
    return `Bot${createHash('sha256').update(String(index)).digest('hex').slice(0, 8)}`;
  }

  private pick<T>(values: readonly T[], index: number): T {
    const value = values[index % values.length];
    if (value === undefined) throw new Error('empty bot catalog');
    return value;
  }

  private publicCodeFor(id: string): string {
    return `b${createHash('sha256').update(id).digest('hex').slice(0, 8)}`;
  }

  private async bumpVersion(): Promise<void> {
    try {
      await this.redis.client.incr('os:bot:ver');
    } catch { /* best effort */ }
  }

  private async acquireLock(key: string, ttlSeconds: number): Promise<boolean> {
    try {
      const result = await this.redis.client.set(key, String(process.pid), {
        NX: true,
        EX: Math.max(10, ttlSeconds),
      });
      return result === 'OK';
    } catch {
      return false; // Never let multiple instances bypass the population and score leases.
    }
  }
}
