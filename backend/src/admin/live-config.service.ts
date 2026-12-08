import { Injectable, Logger, type OnModuleDestroy, type OnModuleInit } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import type { Feature } from '../common/features';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { DEFAULTS, diff, isVersion, effectiveCatalog, LIVE_DOMAINS, validate, type LiveDomain } from './live-config';

interface Published { version: number; payload: Record<string, unknown>; min_client_version: string | null; published_at: string | null }

/**
 * Draft → validate → publish → rollback for runtime-safe configuration. PostgreSQL is the source of truth; every
 * API instance refreshes its cache every 30 s (and immediately after its own publish).
 */
@Injectable()
export class LiveConfigService implements OnModuleInit, OnModuleDestroy {
  private readonly log = new Logger('LiveConfig');
  private cache = new Map<LiveDomain, Published>();
  private timer?: ReturnType<typeof setInterval>;

  constructor(private readonly db: PrismaService, private readonly config: Config) {}

  async onModuleInit(): Promise<void> {
    if (!this.config.enabled('FEATURE_ONLINE_AUTH')) return;
    await this.refresh().catch(() => this.log.warn({ event: 'live_config_refresh_failed' }));
    this.timer = setInterval(() => { void this.refresh().catch(() => undefined); }, 30_000);
    this.timer.unref?.();
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  domain(value: string): LiveDomain {
    if (!(LIVE_DOMAINS as readonly string[]).includes(value)) throw new ApiError(404, 'CONFIG_DOMAIN_NOT_FOUND', 'Unknown configuration domain.');
    return value as LiveDomain;
  }

  async refresh(): Promise<void> {
    const rows = await this.db.liveConfigVersion.findMany({ where: { status: 'PUBLISHED' } });
    const next = new Map<LiveDomain, Published>();
    for (const row of rows) {
      next.set(row.domain as LiveDomain, {
        version: row.version, payload: row.payload as Record<string, unknown>,
        min_client_version: row.minClientVersion, published_at: row.publishedAt?.toISOString() ?? null,
      });
    }
    for (const domain of LIVE_DOMAINS) {
      const incoming = next.get(domain);
      const cached = this.cache.get(domain);
      if (cached && incoming && cached.version > incoming.version) next.set(domain, cached);
    }
    this.cache = next;
    const bots = this.current('bots');
    const ai = this.current('ai');
    this.config.setCompetitionPolicy({...bots.payload,version:bots.version}, {...ai.payload,version:ai.version,...(ai.min_client_version ? {min_client_version:ai.min_client_version} : {})});
    const flags = next.get('flags')?.payload.disabled;
    this.config.setRuntimeDisabled(Array.isArray(flags) ? flags as Feature[] : []);
  }

  current(domain: LiveDomain): Published {
    return this.cache.get(domain) ?? { version: 0, payload: DEFAULTS[domain], min_client_version: null, published_at: null };
  }

  /** What GET /config exposes to clients (no actor ids). */
  publicSnapshot() {
    return { minigames: this.current('minigames'), ads: this.current('ads'), bots: this.current('bots'), ai: this.current('ai') };
  }

  /**
   * Measured from game_start analytics (consented, non-deleting players, last 7 days). Clients older than the
   * config_version field report null and are counted separately, never as a version.
   */
  async clientSync(now = new Date()) {
    const since = new Date(now.getTime() - 7 * 86_400_000);
    const [versions, apps] = await Promise.all([
      this.db.$queryRaw<{ version: number; players: number; runs: number; last_seen: Date }[]>`
        SELECT e."configVersion" AS version, count(DISTINCT e."playerId")::int AS players, count(*)::int AS runs, max(e."occurredAt") AS last_seen
        FROM "AnalyticsEvent" e JOIN "Player" p ON p.id = e."playerId"
        WHERE e.type = 'game_start' AND e."configVersion" IS NOT NULL AND e."occurredAt" >= ${since} AND p."deletingAt" IS NULL
        GROUP BY 1 ORDER BY 1 DESC LIMIT 20`,
      this.db.$queryRaw<{ app_version: string; platform: string; players: number; reporting: number }[]>`
        SELECT e."appVersion" AS app_version, e.platform, count(DISTINCT e."playerId")::int AS players,
          count(DISTINCT e."playerId") FILTER (WHERE e."configVersion" IS NOT NULL)::int AS reporting
        FROM "AnalyticsEvent" e JOIN "Player" p ON p.id = e."playerId"
        WHERE e.type = 'game_start' AND e."occurredAt" >= ${since} AND p."deletingAt" IS NULL
        GROUP BY 1, 2 ORDER BY 3 DESC LIMIT 50`,
    ]);
    return {
      window_days: 7, source: 'AnalyticsEvent game_start (consented clients)',
      applied_versions: versions.map((row) => ({ ...row, last_seen: row.last_seen.toISOString() })),
      last_sync_at: versions.reduce<string | null>((latest, row) => !latest || row.last_seen.toISOString() > latest ? row.last_seen.toISOString() : latest, null),
      app_versions: apps,
    };
  }

  async history(domain: LiveDomain, limit = 50) {
    return {
      current_version: this.current(domain).version,
      // Every registered game merged with the live publication, and what clients report having applied.
      ...(domain === 'minigames' ? { catalog: effectiveCatalog(this.current('minigames').payload), client_sync: await this.clientSync() } : {}),
      items: await this.db.liveConfigVersion.findMany({
        where: { domain }, orderBy: { version: 'desc' }, take: Math.min(100, Math.max(1, limit)),
      }),
    };
  }

  async createDraft(domain: LiveDomain, input: { payload: Record<string, unknown>; note?: string; min_client_version?: string }, actorId: string) {
    if (input.min_client_version !== undefined && !isVersion(input.min_client_version)) {
      throw new ApiError(400, 'INVALID_CLIENT_VERSION', 'min_client_version must be MAJOR.MINOR.PATCH.');
    }
    return this.locked(domain, async (tx) => {
      const version = await this.nextVersion(tx, domain);
      return tx.liveConfigVersion.create({
        data: {
          domain, version, status: 'DRAFT', payload: input.payload as Prisma.InputJsonValue,
          note: input.note ?? null, minClientVersion: input.min_client_version ?? null,
          basedOn: this.current(domain).version || null, createdBy: actorId,
        },
      });
    });
  }

  async preview(domain: LiveDomain, version: number) {
    const row = await this.mustVersion(domain, version);
    const errors = validate(domain, row.payload, { enabled: (flag) => this.config.flags[flag] });
    const published = await this.db.liveConfigVersion.findFirst({ where: { domain, status: 'PUBLISHED' } });
    const before = (published?.payload ?? DEFAULTS[domain]) as Record<string, unknown>;
    return { domain, version, status: row.status, valid: errors.length === 0, errors, changes: diff(before, row.payload as Record<string, unknown>) };
  }

  /** Publishes a validated draft; the previous published version becomes SUPERSEDED (history is kept). */
  async publish(domain: LiveDomain, version: number, actorId: string) {
    const result = await this.locked(domain, async (tx) => {
      const row = await tx.liveConfigVersion.findUnique({ where: { domain_version: { domain, version } } });
      if (!row) throw new ApiError(404, 'CONFIG_VERSION_NOT_FOUND', 'Configuration version not found.');
      if (row.status !== 'DRAFT') throw new ApiError(409, 'CONFIG_NOT_DRAFT', 'Only drafts can be published.');
      const errors = validate(domain, row.payload, { enabled: (flag) => this.config.flags[flag] });
      if (errors.length) throw new ApiError(422, 'CONFIG_INVALID', `Configuration is invalid: ${errors.slice(0, 10).join(', ')}`);
      const previous = await tx.liveConfigVersion.findFirst({ where: { domain, status: 'PUBLISHED' } });
      if (previous && row.version <= previous.version) {
        throw new ApiError(409, 'CONFIG_STALE_DRAFT', 'Create a new draft from the current policy before publishing.');
      }
      if (previous) await tx.liveConfigVersion.update({ where: { id: previous.id }, data: { status: 'SUPERSEDED' } });
      const published = await tx.liveConfigVersion.update({
        where: { id: row.id }, data: { status: 'PUBLISHED', publishedBy: actorId, publishedAt: new Date() },
      });
      return { previous, published };
    });
    await this.refresh();
    return result;
  }

  /** Rollback = a new version with an older payload, published at once. Nothing is rewritten. */
  async rollback(domain: LiveDomain, toVersion: number, actorId: string, note?: string) {
    const target = await this.mustVersion(domain, toVersion);
    if (!['PUBLISHED', 'SUPERSEDED'].includes(target.status)) {
      throw new ApiError(409, 'CONFIG_NOT_PUBLISHED_BEFORE', 'Only previously published versions can be restored.');
    }
    const draft = await this.createDraft(domain, {
      payload: target.payload as Record<string, unknown>, note: note ?? `rollback to v${toVersion}`,
      ...(target.minClientVersion ? { min_client_version: target.minClientVersion } : {}),
    }, actorId);
    return this.publish(domain, draft.version, actorId);
  }

  async discard(domain: LiveDomain, version: number) {
    const row = await this.mustVersion(domain, version);
    if (row.status !== 'DRAFT') throw new ApiError(409, 'CONFIG_NOT_DRAFT', 'Only drafts can be discarded.');
    return this.db.liveConfigVersion.update({ where: { id: row.id }, data: { status: 'DISCARDED' } });
  }

  private async mustVersion(domain: LiveDomain, version: number) {
    const row = await this.db.liveConfigVersion.findUnique({ where: { domain_version: { domain, version } } });
    if (!row) throw new ApiError(404, 'CONFIG_VERSION_NOT_FOUND', 'Configuration version not found.');
    return row;
  }

  private async nextVersion(tx: Prisma.TransactionClient, domain: LiveDomain) {
    const max = await tx.liveConfigVersion.aggregate({ where: { domain }, _max: { version: true } });
    return (max._max.version ?? 0) + 1;
  }

  /** One writer per domain at a time (transaction-scoped advisory lock). */
  private locked<T>(domain: LiveDomain, work: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.db.$transaction(async (tx) => {
      await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext(${`os43:liveconfig:${domain}`}))`;
      return work(tx);
    });
  }
}
