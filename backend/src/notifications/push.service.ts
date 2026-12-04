import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';

export const DEFAULT_PUSH_PREFS = {
  social: true,
  duels: true,
  daily: true,
  seasons: true,
  quiet_hours_start: null as number | null,
  quiet_hours_end: null as number | null,
  daily_reminder_hour: 9,
  timezone: 'UTC',
};

const KIND_CATEGORY: Record<string, keyof typeof DEFAULT_PUSH_PREFS> = {
  friend_request: 'social',
  friend_accepted: 'social',
  DUEL_INVITED: 'duels',
  DUEL_ACCEPTED: 'duels',
  DUEL_OPPONENT_COMPLETED: 'duels',
  DUEL_COMPLETED: 'duels',
  DUEL_EXPIRING: 'duels',
  DAILY_CHALLENGE_NEW: 'daily',
  DAILY_STREAK_REMINDER: 'daily',
  SEASON_STARTED: 'seasons',
  SEASON_ENDING: 'seasons',
  SEASON_COMPLETED: 'seasons',
  SEASON_REWARD_GRANTED: 'seasons',
};

@Injectable()
export class PushService implements OnModuleInit, OnModuleDestroy {
  private readonly log = new Logger(PushService.name);
  private timer?: ReturnType<typeof setInterval>;
  private running?: Promise<void>;

  constructor(private readonly db: PrismaService, private readonly config: Config) {}

  onModuleInit(): void {
    if (!this.config.enabled('FEATURE_ONLINE_AUTH')) return;
    this.timer = setInterval(() => {
      if (this.running) return;
      this.running = this.drain()
        .then(() => undefined)
        .catch((error) => this.log.warn(`Push drain failed: ${String(error)}`))
        .finally(() => { this.running = undefined; });
    }, 20_000);
    this.timer.unref();
  }

  async onModuleDestroy(): Promise<void> {
    if (this.timer) clearInterval(this.timer);
    await this.running;
  }

  async registerDevice(playerId: string, input: {
    device_id: string;
    platform: string;
    push_token?: string;
    app_version?: string;
  }) {
    if (!input.device_id || input.device_id.length > 128) {
      throw new ApiError(400, 'INVALID_DEVICE', 'Device id is invalid.');
    }
    const platform = ['android', 'ios'].includes(input.platform) ? input.platform : 'unknown';
    const pushToken = input.push_token?.trim() || null;
    if (pushToken && pushToken.length > 512) {
      throw new ApiError(400, 'INVALID_PUSH_TOKEN', 'Push token is invalid.');
    }
    // Account switch: detach token from other players.
    if (pushToken) {
      await this.db.playerDevice.updateMany({
        where: { pushToken, NOT: { playerId } },
        data: { pushToken: null, pushEnabled: false },
      });
    }
    await this.db.playerDevice.upsert({
      where: { playerId_deviceId: { playerId, deviceId: input.device_id } },
      create: {
        playerId,
        deviceId: input.device_id,
        platform,
        pushToken,
        pushEnabled: Boolean(pushToken),
        appVersion: input.app_version?.slice(0, 32),
        lastSeenAt: new Date(),
      },
      update: {
        platform,
        pushToken,
        pushEnabled: Boolean(pushToken),
        appVersion: input.app_version?.slice(0, 32),
        lastSeenAt: new Date(),
      },
    });
    return { registered: true };
  }

  async unregisterDevice(playerId: string, deviceId: string) {
    await this.db.playerDevice.updateMany({
      where: { playerId, deviceId },
      data: { pushToken: null, pushEnabled: false },
    });
    return { unregistered: true };
  }

  async preferences(playerId: string) {
    const settings = await this.db.playerSettings.findUnique({ where: { playerId } });
    const values = (settings?.values ?? {}) as Record<string, unknown>;
    const push = (values.push ?? {}) as Record<string, unknown>;
    return { preferences: { ...DEFAULT_PUSH_PREFS, ...push } };
  }

  async updatePreferences(playerId: string, raw: Record<string, unknown>) {
    const next = {
      social: raw.social !== false,
      duels: raw.duels !== false,
      daily: raw.daily !== false,
      seasons: raw.seasons !== false,
      quiet_hours_start: numberOrNull(raw.quiet_hours_start),
      quiet_hours_end: numberOrNull(raw.quiet_hours_end),
      daily_reminder_hour: clampHour(raw.daily_reminder_hour, 9),
      timezone: typeof raw.timezone === 'string' && raw.timezone.length <= 64 ? raw.timezone : 'UTC',
    };
    const existing = await this.db.playerSettings.findUnique({ where: { playerId } });
    const previous = (existing?.values && typeof existing.values === 'object' && !Array.isArray(existing.values))
      ? (existing.values as Record<string, unknown>)
      : {};
    await this.db.playerSettings.upsert({
      where: { playerId },
      create: { playerId, values: { push: next } },
      update: {
        values: { ...previous, push: next } as Prisma.InputJsonValue,
      },
    });
    return { preferences: next };
  }

  /** Enqueue push after SocialNotification create. Safe without FCM credentials. */
  async enqueueFromNotification(
    playerId: string, kind: string, dedupeKey: string, payload: Record<string, unknown>,
  ) {
    const category = KIND_CATEGORY[kind];
    if (!category) return;
    const prefs = (await this.preferences(playerId)).preferences;
    if (prefs[category] === false) return;
    if (inQuietHours(prefs)) return;
    // Strip secrets from payload — never ship tokens/PII beyond public codes.
    const safePayload = sanitizePayload(payload);
    await this.db.pushOutbox.createMany({
      data: [{
        playerId,
        kind,
        dedupeKey: dedupeKey.slice(0, 96),
        payload: safePayload,
        status: 'PENDING',
        availableAt: new Date(),
      }],
      skipDuplicates: true,
    });
  }

  async drain(limit = 50): Promise<{ processed: number; sent: number; failed: number }> {
    const rows = await this.db.pushOutbox.findMany({
      where: { status: 'PENDING', availableAt: { lte: new Date() } },
      orderBy: { createdAt: 'asc' },
      take: limit,
    });
    let sent = 0;
    let failed = 0;
    for (const row of rows) {
      try {
        const prefs = (await this.preferences(row.playerId)).preferences;
        const category = KIND_CATEGORY[row.kind];
        if ((category && prefs[category] === false) || inQuietHours(prefs)) {
          await this.db.pushOutbox.update({
            where: { id: row.id },
            data: { status: 'SKIPPED', updatedAt: new Date(), lastError: 'PREFS_OR_QUIET' },
          });
          continue;
        }
        const devices = await this.db.playerDevice.findMany({
          where: { playerId: row.playerId, pushEnabled: true, pushToken: { not: null } },
        });
        if (!devices.length) {
          await this.db.pushOutbox.update({
            where: { id: row.id },
            data: { status: 'SKIPPED', updatedAt: new Date(), lastError: 'NO_DEVICE' },
          });
          continue;
        }
        const delivered = await this.deliver(devices.map((d) => d.pushToken!), row.kind, row.payload);
        if (!delivered.configured) {
          await this.db.pushOutbox.update({
            where: { id: row.id },
            data: {
              status: 'BLOCKED',
              updatedAt: new Date(),
              lastError: 'FCM_CREDENTIALS_MISSING',
              attempts: { increment: 1 },
            },
          });
          failed += 1;
          continue;
        }
        if (delivered.invalidTokens.length) {
          await this.db.playerDevice.updateMany({
            where: { pushToken: { in: delivered.invalidTokens } },
            data: { pushToken: null, pushEnabled: false },
          });
        }
        await this.db.pushOutbox.update({
          where: { id: row.id },
          data: { status: 'SENT', updatedAt: new Date(), attempts: { increment: 1 }, lastError: null },
        });
        sent += 1;
      } catch (error) {
        const attempts = row.attempts + 1;
        const delay = Math.min(3600, 30 * 2 ** Math.min(attempts, 6));
        await this.db.pushOutbox.update({
          where: { id: row.id },
          data: {
            status: attempts >= 8 ? 'FAILED' : 'PENDING',
            attempts,
            availableAt: new Date(Date.now() + delay * 1000),
            lastError: String(error).slice(0, 150),
            updatedAt: new Date(),
          },
        });
        failed += 1;
      }
    }
    return { processed: rows.length, sent, failed };
  }

  /**
   * Real FCM HTTP v1 send when FIREBASE_PROJECT_ID + GOOGLE_APPLICATION_CREDENTIALS
   * (or ADC) are available via firebase-admin messaging. Without credentials → BLOCKED.
   */
  private async deliver(
    tokens: string[], kind: string, payload: unknown,
  ): Promise<{ configured: boolean; invalidTokens: string[] }> {
    try {
      const { getApps } = await import('firebase-admin/app');
      const { getMessaging } = await import('firebase-admin/messaging');
      if (!getApps().length) {
        return { configured: false, invalidTokens: [] };
      }
      const response = await getMessaging().sendEachForMulticast({
        tokens,
        notification: {
          title: titleFor(kind),
          body: bodyFor(kind, payload),
        },
        data: {
          kind,
          payload: JSON.stringify(payload ?? {}),
        },
      });
      const invalidTokens: string[] = [];
      response.responses.forEach((entry: { success: boolean; error?: { code?: string } }, index: number) => {
        if (!entry.success && entry.error?.code === 'messaging/registration-token-not-registered') {
          invalidTokens.push(tokens[index]!);
        }
      });
      return { configured: true, invalidTokens };
    } catch {
      return { configured: false, invalidTokens: [] };
    }
  }
}

function numberOrNull(value: unknown): number | null {
  if (value === null || value === undefined || value === '') return null;
  const num = Number(value);
  if (!Number.isInteger(num) || num < 0 || num > 23) return null;
  return num;
}

function clampHour(value: unknown, fallback: number): number {
  const num = Number(value);
  if (!Number.isInteger(num) || num < 0 || num > 23) return fallback;
  return num;
}

function inQuietHours(prefs: typeof DEFAULT_PUSH_PREFS): boolean {
  if (prefs.quiet_hours_start == null || prefs.quiet_hours_end == null) return false;
  const hour = new Date().getUTCHours(); // timezone-aware scheduling deferred; prefs stored for client/OS-26
  const start = prefs.quiet_hours_start;
  const end = prefs.quiet_hours_end;
  if (start === end) return false;
  if (start < end) return hour >= start && hour < end;
  return hour >= start || hour < end;
}

function sanitizePayload(payload: Record<string, unknown>): Prisma.InputJsonValue {
  const blocked = /token|secret|password|authorization|receipt/i;
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(payload)) {
    if (blocked.test(key)) continue;
    if (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean' || value === null) {
      out[key] = value;
    }
  }
  return out as Prisma.InputJsonValue;
}

function titleFor(kind: string): string {
  switch (kind) {
    case 'friend_request': return 'Friend request';
    case 'friend_accepted': return 'Friend accepted';
    case 'DUEL_INVITED': return 'Duel invite';
    case 'DUEL_ACCEPTED': return 'Duel accepted';
    case 'DUEL_OPPONENT_COMPLETED': return 'Opponent finished';
    case 'DUEL_COMPLETED': return 'Duel complete';
    case 'DUEL_EXPIRING': return 'Duel expiring';
    case 'DAILY_CHALLENGE_NEW': return 'Daily challenge';
    case 'DAILY_STREAK_REMINDER': return 'Streak reminder';
    case 'SEASON_STARTED': return 'Season started';
    case 'SEASON_ENDING': return 'Season ending';
    case 'SEASON_COMPLETED': return 'Season complete';
    case 'SEASON_REWARD_GRANTED': return 'Season rewards';
    default: return 'Reflex Rush';
  }
}

function bodyFor(kind: string, _payload: unknown): string {
  switch (kind) {
    case 'friend_request': return 'Someone wants to be friends.';
    case 'DUEL_INVITED': return 'You have a new duel invite.';
    case 'SEASON_ENDING': return 'Less than 24 hours left in the season.';
    case 'SEASON_REWARD_GRANTED': return 'Your season rewards are ready.';
    default: return 'Open Reflex Rush for details.';
  }
}
