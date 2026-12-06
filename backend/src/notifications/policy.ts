import { CATEGORIES, type Category } from './catalog';

/** Pure policy: preferences, timezone math, quiet hours and the engagement budget. No I/O. */

export interface NotificationPrefs {
  enabled: boolean;
  social: boolean;
  duels: boolean;
  challenges: boolean;
  rewards: boolean;
  seasons: boolean;
  achievements: boolean;
  reminders: boolean;
  /** Promotional campaigns are opt-in. */
  announcements: boolean;
  quiet_hours_enabled: boolean;
  quiet_hours_start: string;
  quiet_hours_end: string;
  timezone: string;
  locale: string;
}

export const DEFAULT_PREFS: NotificationPrefs = {
  enabled: true, social: true, duels: true, challenges: true, rewards: true, seasons: true, achievements: true,
  reminders: true, announcements: false, quiet_hours_enabled: true, quiet_hours_start: '22:00', quiet_hours_end: '09:00',
  timezone: 'UTC', locale: 'en',
};

export interface PolicyLimits {
  maxDaily: number;
  maxWeekly: number;
  minIntervalHours: number;
  quietStart: number;
  quietEnd: number;
}

export type Decision =
  | { action: 'SEND' }
  | { action: 'DEFER'; until: Date; reason: string }
  | { action: 'SKIP'; reason: string };

const CLOCK = /^([01]\d|2[0-3]):([0-5]\d)$/;

export function validTimezone(value: unknown): value is string {
  if (typeof value !== 'string' || !value || value.length > 64) return false;
  try {
    new Intl.DateTimeFormat('en-US', { timeZone: value });
    return true;
  } catch {
    return false;
  }
}

export function clockMinutes(value: string, fallback: number): number {
  const match = CLOCK.exec(value);
  return match ? Number(match[1]) * 60 + Number(match[2]) : fallback;
}

/** Wall-clock parts in an IANA zone (DST-aware via Intl). Invalid zones fall back to UTC. */
export function localParts(at: Date, timezone: string): { date: string; minutes: number; weekday: number } {
  const zone = validTimezone(timezone) ? timezone : 'UTC';
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: zone, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit',
    weekday: 'short', hourCycle: 'h23',
  }).formatToParts(at);
  const get = (type: string) => parts.find((p) => p.type === type)?.value ?? '';
  const weekday = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'].indexOf(get('weekday'));
  return {
    date: `${get('year')}-${get('month')}-${get('day')}`,
    minutes: Number(get('hour')) * 60 + Number(get('minute')),
    weekday,
  };
}

export function inWindow(minutes: number, start: number, end: number): boolean {
  if (start === end) return false;
  return start < end ? minutes >= start && minutes < end : minutes >= start || minutes < end;
}

/** Merges stored JSON (including the pre-OS-40 shape) into the current preference shape. */
export function normalizePrefs(raw: unknown): NotificationPrefs {
  const value = (raw && typeof raw === 'object' && !Array.isArray(raw) ? raw : {}) as Record<string, unknown>;
  const prefs: NotificationPrefs = { ...DEFAULT_PREFS };
  for (const key of ['enabled', ...CATEGORIES, 'quiet_hours_enabled'] as const) {
    if (typeof value[key] === 'boolean') prefs[key] = value[key] as boolean;
  }
  if (typeof value.daily === 'boolean' && typeof value.challenges !== 'boolean') prefs.challenges = value.daily;
  for (const key of ['quiet_hours_start', 'quiet_hours_end'] as const) {
    const v = value[key];
    if (typeof v === 'string' && CLOCK.test(v)) prefs[key] = v;
    else if (typeof v === 'number' && Number.isInteger(v) && v >= 0 && v <= 23) prefs[key] = `${String(v).padStart(2, '0')}:00`;
  }
  if (validTimezone(value.timezone)) prefs.timezone = value.timezone;
  if (typeof value.locale === 'string') prefs.locale = value.locale.toLowerCase().startsWith('tr') ? 'tr' : 'en';
  return prefs;
}

/** Validates a PATCH body; unknown keys are ignored, invalid values rejected by returning an error code. */
export function applyPrefsPatch(current: NotificationPrefs, patch: Record<string, unknown>): NotificationPrefs | string {
  const next = { ...current };
  for (const [key, value] of Object.entries(patch)) {
    if (key === 'enabled' || key === 'quiet_hours_enabled' || (CATEGORIES as readonly string[]).includes(key) || key === 'daily') {
      if (typeof value !== 'boolean') return 'INVALID_PREFERENCE';
      (next as unknown as Record<string, unknown>)[key === 'daily' ? 'challenges' : key] = value;
    } else if (key === 'quiet_hours_start' || key === 'quiet_hours_end') {
      if (typeof value !== 'string' || !CLOCK.test(value)) return 'INVALID_QUIET_HOURS';
      next[key] = value;
    } else if (key === 'timezone') {
      if (!validTimezone(value)) return 'INVALID_TIMEZONE';
      next.timezone = value;
    } else if (key === 'locale') {
      next.locale = typeof value === 'string' && value.toLowerCase().startsWith('tr') ? 'tr' : 'en';
    }
  }
  return next;
}

/**
 * Decides whether a push may go out now. `sentEngagement` = send times of this player's engagement pushes in the
 * last 7 days; callers must hold the player's engagement row lock so concurrent workers see the same budget.
 */
export function decide(input: {
  now: Date;
  prefs: NotificationPrefs;
  category: Category;
  engagement: boolean;
  sentEngagement: Date[];
  limits: PolicyLimits;
}): Decision {
  const { now, prefs, category, engagement, sentEngagement, limits } = input;
  if (!prefs.enabled) return { action: 'SKIP', reason: 'PREFS_DISABLED' };
  if (prefs[category] === false) return { action: 'SKIP', reason: 'CATEGORY_DISABLED' };
  const local = localParts(now, prefs.timezone);
  const quietStart = prefs.quiet_hours_enabled ? clockMinutes(prefs.quiet_hours_start, limits.quietStart) : limits.quietStart;
  const quietEnd = prefs.quiet_hours_enabled ? clockMinutes(prefs.quiet_hours_end, limits.quietEnd) : limits.quietEnd;
  // Engagement always honours quiet hours; transactional pushes only when the player enabled them.
  if ((engagement || prefs.quiet_hours_enabled) && inWindow(local.minutes, quietStart, quietEnd)) {
    const wait = (quietEnd - local.minutes + 1440) % 1440;
    return { action: 'DEFER', until: new Date(now.getTime() + wait * 60_000), reason: 'QUIET_HOURS' };
  }
  if (!engagement) return { action: 'SEND' };
  const weekAgo = now.getTime() - 7 * 86_400_000;
  const recent = sentEngagement.filter((t) => t.getTime() > weekAgo && t.getTime() <= now.getTime());
  if (recent.length >= limits.maxWeekly) return { action: 'SKIP', reason: 'WEEKLY_CAP' };
  const today = recent.filter((t) => localParts(t, prefs.timezone).date === local.date);
  if (today.length >= limits.maxDaily) return { action: 'SKIP', reason: 'DAILY_CAP' };
  const last = Math.max(0, ...recent.map((t) => t.getTime()));
  const gap = limits.minIntervalHours * 3_600_000;
  if (last && now.getTime() - last < gap) {
    return { action: 'DEFER', until: new Date(last + gap), reason: 'MIN_INTERVAL' };
  }
  return { action: 'SEND' };
}

/** Exponential backoff with full jitter, capped at one hour. */
export function backoffMs(attempt: number, random: () => number = Math.random): number {
  const base = Math.min(3_600_000, 30_000 * 2 ** Math.max(0, attempt - 1));
  return Math.round(base / 2 + random() * (base / 2));
}

/**
 * Inactivity stage for a player last active at `lastActiveAt`. Returns the highest due stage index (1-based) that is
 * greater than the already-sent stage, or 0. Stages never repeat inside one inactivity cycle and stop after the last.
 */
export function dueRetentionStage(now: Date, lastActiveAt: Date, sentStage: number, days: number[]): number {
  const inactiveDays = (now.getTime() - lastActiveAt.getTime()) / 86_400_000;
  let due = 0;
  days.forEach((d, index) => { if (inactiveDays >= d) due = index + 1; });
  return due > sentStage ? due : 0;
}
