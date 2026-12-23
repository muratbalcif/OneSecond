import type { AiPolicy, BotPolicy } from './competition-policy';
import { Injectable } from '@nestjs/common';
import { readFileSync } from 'node:fs';
import { ApiError } from '../common/http';
import { FEATURES, type Feature } from '../common/features';
import { parseAdminKeys } from '../admin/admin-auth';

function envBoolean(name: string, fallback = false): boolean {
  const value = process.env[name];
  if (value === undefined || value === '') return fallback;
  if (value === 'true' || value === '1') return true;
  if (value === 'false' || value === '0') return false;
  throw new Error(`${name} must be true or false`);
}

function envInt(name: string, fallback: number, minimum: number, maximum: number): number {
  const value = process.env[name] || String(fallback);
  if (!/^\d+$/.test(value) || Number(value) < minimum || Number(value) > maximum) {
    throw new Error(`${name} is outside the allowed range`);
  }
  return Number(value);
}

function envUrl(name: string, protocols: string[], required = true): string {
  const value = process.env[name]?.trim() ?? '';
  if (!value && !required) return '';
  let url: URL;
  try { url = new URL(value); } catch { throw new Error(`${name} must be a valid URL`); }
  if (!protocols.includes(url.protocol) || !url.hostname) {
    throw new Error(`${name} uses an unsupported URL scheme`);
  }
  return value;
}

/** "HH:MM" → minutes after midnight. */
function envClock(name: string, fallback: string): number {
  const value = process.env[name]?.trim() || fallback;
  const match = /^([01]\d|2[0-3]):([0-5]\d)$/.exec(value);
  if (!match) throw new Error(`${name} must be HH:MM`);
  return Number(match[1]) * 60 + Number(match[2]);
}

/** Empty or a real calendar day. */
function envDay(name: string): string {
  const value = process.env[name]?.trim() ?? '';
  if (value && (!/^\d{4}-\d\d-\d\d$/.test(value) || !new Date(`${value}T00:00:00Z`).toJSON()?.startsWith(value))) {
    throw new Error(`${name} must be YYYY-MM-DD`);
  }
  return value;
}

function envDays(name: string, fallback: string): number[] {
  const values = (process.env[name]?.trim() || fallback).split(',').map((v) => Number(v.trim()));
  if (!values.length || values.some((v, i) => !Number.isInteger(v) || v < 1 || v > 365 || (i > 0 && v <= values[i - 1]!))) {
    throw new Error(`${name} must be ascending day numbers`);
  }
  return values;
}

@Injectable()
export class Config {
  readonly production = process.env.NODE_ENV === 'production';
  readonly port = envInt('PORT', 3500, 1, 65535);
  readonly bodyLimit = envInt('BODY_LIMIT_BYTES', 131_072, 4096, 1_048_576);
  readonly databaseUrl = envUrl('DATABASE_URL', ['postgresql:', 'postgres:']);
  readonly redisUrl = envUrl('REDIS_URL', ['redis:', 'rediss:']);
  readonly firebaseProjectId = process.env.FIREBASE_PROJECT_ID?.trim() ?? '';
  readonly firebaseServiceAccountPath = process.env.FIREBASE_SERVICE_ACCOUNT_PATH?.trim() ?? '';
  /** Shared HMAC secret with MZG Studio purchase grant dispatcher. */
  readonly purchaseGrantSecret = process.env.PURCHASE_GRANT_SECRET?.trim() ?? '';
  /** Public Firebase web API key; Firebase sends the recovery emails and checks passwords reset through them. */
  readonly firebaseWebApiKey = process.env.FIREBASE_WEB_API_KEY?.trim() ?? '';
  /** OS-43A admin gateway keys (never PURCHASE_GRANT_SECRET). Several ids may be active during rotation. */
  readonly adminKeys = parseAdminKeys(process.env.ADMIN_API_KEYS);
  readonly adminRateLimitPerMinute = envInt('ADMIN_RATE_LIMIT_PER_MINUTE', 300, 10, 10_000);
  /** Grants above this need economy.grant.large; above the max they are refused. */
  readonly adminLargeGrantSc = envInt('ADMIN_LARGE_GRANT_SC', 5000, 1, 1_000_000);
  readonly adminMaxGrantSc = envInt('ADMIN_MAX_GRANT_SC', 100_000, 1, 10_000_000);
  /** Players that may receive admin test notifications (QA accounts). Empty = test sends refused. */
  readonly adminTestPlayerIds: readonly string[] = (process.env.ADMIN_TEST_PLAYER_IDS ?? '').split(',').map((v) => v.trim()).filter(Boolean)
    .map((v) => {
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v)) throw new Error('ADMIN_TEST_PLAYER_IDS must be player UUIDs');
      return v.toLowerCase();
    });
  /** Runtime kill switches published through live config (can only turn an env-enabled feature off). */
  botPolicy: BotPolicy = {version:0};
  aiPolicy: AiPolicy = {version:0};
  private competitionDisabled: ReadonlySet<Feature> = new Set();
  private runtimeDisabled: ReadonlySet<Feature> = new Set();
  /** Optional allow-list for AdMob SSV callbacks (ad unit numeric ids, comma separated). Empty = any unit. */
  readonly adMobRewardedAdUnits = (process.env.ADMOB_SSV_AD_UNITS ?? '').split(',').map((v) => v.trim()).filter(Boolean);
  readonly publicApiBaseUrl = envUrl('PUBLIC_API_BASE_URL', this.production ? ['https:'] : ['https:', 'http:'], this.production);
  readonly logLevel = process.env.LOG_LEVEL || 'info';
  readonly rateLimitEnabled = envBoolean('RATE_LIMIT_ENABLED', true);
  readonly ipRequestsPerMinute = envInt('RATE_LIMIT_IP_PER_MINUTE', 180, 1, 10000);
  readonly uidRequestsPerMinute = envInt('RATE_LIMIT_UID_PER_MINUTE', 120, 1, 10000);
  readonly lookupRequestsPerMinute = envInt('RATE_LIMIT_LOOKUP_PER_MINUTE', 15, 1, 1000);
  readonly submissionRequestsPerMinute = envInt('RATE_LIMIT_SUBMISSION_PER_MINUTE', 12, 1, 1000);
  readonly trustProxy = process.env.TRUST_PROXY?.trim() ?? '';
  readonly allowedOrigins = (process.env.ALLOWED_ORIGINS ?? '').split(',').map((v) => v.trim()).filter(Boolean);
  readonly flags = this.readFlags();
  readonly botPlayerCount = envInt('BOT_PLAYER_COUNT', 100, 0, 500);
  readonly botLeaderboardTargetSize = envInt('BOT_LEADERBOARD_TARGET_SIZE', 100, 1, 500);
  readonly botScoreUpdateIntervalMinutes = envInt('BOT_SCORE_UPDATE_INTERVAL_MINUTES', 30, 1, 1440);
  /** OS-37 matchmaking tuning (seconds / rounds). */
  readonly matchmakingTimeoutSeconds = envInt('MATCHMAKING_TIMEOUT_SECONDS', 15, 5, 120);
  readonly matchmakingBotFallbackSeconds = envInt('MATCHMAKING_BOT_FALLBACK_SECONDS', 10, 5, 120);
  readonly aiBattleRoundCount = envInt('AI_BATTLE_ROUND_COUNT', 10, 10, 10);
  /**
   * First UTC day (YYYY-MM-DD) on which new competitive runs draw from the full game catalog; empty = the original ten.
   * Set it once players have the app version that can draw those games: older apps cannot show them.
   */
  readonly fullGameCatalogFrom = envDay('FULL_GAME_CATALOG_FROM');
  /** OS-40 notification worker + policy (see OS40_RETENTION_POLICY.md). */
  readonly notificationWorkerEnabled = envBoolean('NOTIFICATION_WORKER_ENABLED', false);
  readonly notificationWorkerIntervalSeconds = envInt('NOTIFICATION_WORKER_INTERVAL_SECONDS', 30, 5, 3600);
  readonly notificationBatchSize = envInt('NOTIFICATION_BATCH_SIZE', 100, 1, 1000);
  readonly notificationMaxRetries = envInt('NOTIFICATION_MAX_RETRIES', 5, 1, 20);
  readonly notificationMaxDailyReminders = envInt('NOTIFICATION_MAX_DAILY_REMINDERS', 2, 0, 10);
  readonly notificationMaxWeeklyEngagement = envInt('NOTIFICATION_MAX_WEEKLY_ENGAGEMENT', 5, 0, 50);
  readonly notificationMinReminderIntervalHours = envInt('NOTIFICATION_MIN_REMINDER_INTERVAL_HOURS', 6, 0, 48);
  readonly notificationQuietHoursStart = envClock('NOTIFICATION_QUIET_HOURS_START', '22:00');
  readonly notificationQuietHoursEnd = envClock('NOTIFICATION_QUIET_HOURS_END', '09:00');
  readonly notificationRetentionDays = envDays('NOTIFICATION_RETENTION_DAYS', '2,5,10,30');
  readonly notificationHistoryRetentionDays = envInt('NOTIFICATION_HISTORY_RETENTION_DAYS', 90, 1, 3650);
  readonly notificationDeliveryLogRetentionDays = envInt('NOTIFICATION_DELIVERY_LOG_RETENTION_DAYS', 30, 1, 3650);
  readonly ticketSigningKey: Buffer;

  constructor() {
    const keyPath = process.env.COMPETITIVE_TICKET_SIGNING_KEY_PATH;
    const supplied = keyPath
      ? readFileSync(keyPath, 'utf8').trim()
      : process.env.COMPETITIVE_TICKET_SIGNING_KEY ?? '';
    this.ticketSigningKey = Buffer.from(supplied, 'utf8');
    if ((this.enabled('FEATURE_RANKED_PLAY') || this.enabled('FEATURE_DUELS')
        || this.enabled('FEATURE_ONLINE_DAILY_CHALLENGES') || this.enabled('FEATURE_MANAGED_CHALLENGES')) && this.ticketSigningKey.length < 32) {
      throw new Error('COMPETITIVE_TICKET_SIGNING_KEY requires at least 32 bytes');
    }
    if (envBoolean('FEATURE_AI_RANKED_MATCHES')) {
      throw new Error('FEATURE_AI_RANKED_MATCHES must stay false: AI matches never change ranked RP');
    }
    if (this.production && this.enabled('FEATURE_ADMOB_SSV') && this.adMobRewardedAdUnits.length === 0) {
      throw new Error('ADMOB_SSV_AD_UNITS is required when production SSV is enabled');
    }
    if (this.enabled('FEATURE_RECOVERY_EMAIL') && !this.firebaseWebApiKey) {
      throw new Error('FIREBASE_WEB_API_KEY is required when recovery email is enabled');
    }
    if (this.production && process.env.FIREBASE_AUTH_EMULATOR_HOST) {
      throw new Error('FIREBASE_AUTH_EMULATOR_HOST is forbidden in production');
    }
    if (this.enabled('FEATURE_ONLINE_AUTH') && !/^[a-z0-9][a-z0-9-]{2,62}$/.test(this.firebaseProjectId)) {
      throw new Error('FIREBASE_PROJECT_ID is required for online authentication');
    }
    if (!['trace', 'debug', 'info', 'warn', 'error'].includes(this.logLevel)) {
      throw new Error('LOG_LEVEL is invalid');
    }
    if (this.trustProxy && !/^(loopback|linklocal|uniquelocal|[0-9a-fA-F.:]+(?:\/\d{1,3})?)(?:\s*,\s*(loopback|linklocal|uniquelocal|[0-9a-fA-F.:]+(?:\/\d{1,3})?))*$/.test(this.trustProxy)) {
      throw new Error('TRUST_PROXY must list trusted network addresses');
    }
    for (const origin of this.allowedOrigins) {
      let parsed: URL;
      try { parsed = new URL(origin); } catch { throw new Error('ALLOWED_ORIGINS contains an invalid origin'); }
      if (parsed.origin !== origin || !(this.production ? ['https:'] : ['https:', 'http:']).includes(parsed.protocol)) {
        throw new Error('ALLOWED_ORIGINS contains an invalid origin');
      }
    }
  }

  private readFlags(): Readonly<Record<Feature, boolean>> {
    const flags = {} as Record<Feature, boolean>;
    for (const feature of FEATURES) flags[feature] = envBoolean(feature);
    const auth = flags.FEATURE_ONLINE_AUTH;
    for (const feature of FEATURES) flags[feature] = flags[feature] && auth;
    return Object.freeze(flags);
  }

  /** Catalog version for a run created at `now` (undefined = original). Whole UTC days, so a daily never changes midway. */
  gameCatalog(now = new Date()): 3 | undefined {
    return this.fullGameCatalogFrom && now.toISOString().slice(0, 10) >= this.fullGameCatalogFrom ? 3 : undefined;
  }

  enabled(feature: Feature): boolean {
    return feature !== 'FEATURE_AI_RANKED_MATCHES' && this.flags[feature]
      && !this.runtimeDisabled.has(feature) && !this.competitionDisabled.has(feature);
  }

  /** Env flags after runtime kill switches; what clients see in GET /config. */
  effectiveFlags(): Record<Feature, boolean> {
    const out = {} as Record<Feature, boolean>;
    for (const feature of FEATURES) out[feature] = this.enabled(feature);
    return out;
  }

  setRuntimeDisabled(features: Iterable<Feature>): void {
    this.runtimeDisabled = new Set(features);
  }

  setCompetitionPolicy(bots: BotPolicy & Record<string, unknown>, ai: AiPolicy & Record<string, unknown>): void {
    this.botPolicy = bots;
    this.aiPolicy = ai;
    const fields: [unknown, Feature][] = [
      [bots.enabled,'FEATURE_BOT_PLAYERS'], [bots.leaderboards,'FEATURE_BOT_LEADERBOARDS'],
      [bots.dynamic_scores,'FEATURE_BOT_DYNAMIC_SCORES'], [bots.auto_reduction,'FEATURE_BOT_AUTO_REDUCTION'],
      [ai.quick_match,'FEATURE_QUICK_MATCH'], [ai.ai_battle,'FEATURE_AI_BATTLE'],
      [ai.adaptive_difficulty,'FEATURE_AI_ADAPTIVE_DIFFICULTY'], [ai.fallback,'FEATURE_AI_MATCHMAKING_FALLBACK'],
    ];
    const disabled = new Set(fields.filter(([value])=>value === false).map(([,feature])=>feature));
    if (disabled.has('FEATURE_BOT_PLAYERS')) {
      for (const feature of ['FEATURE_BOT_LEADERBOARDS','FEATURE_BOT_DYNAMIC_SCORES','FEATURE_BOT_AUTO_REDUCTION'] as const) disabled.add(feature);
    }
    if (disabled.has('FEATURE_QUICK_MATCH') || disabled.has('FEATURE_AI_BATTLE')) disabled.add('FEATURE_AI_MATCHMAKING_FALLBACK');
    this.competitionDisabled = disabled;
  }

  require(feature: Feature): void {
    if (!this.enabled(feature)) {
      throw new ApiError(404, 'FEATURE_DISABLED', 'This feature is currently unavailable.');
    }
  }
}
