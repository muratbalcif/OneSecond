/**
 * OS-40 notification catalog: one typed entry per event with category, delivery class, deep-link destination,
 * TTL and versioned EN/TR templates. Every text describes real game state supplied by the caller.
 */

export const CATEGORIES = [
  'social', 'duels', 'challenges', 'rewards', 'seasons', 'achievements', 'reminders', 'announcements',
] as const;
export type Category = (typeof CATEGORIES)[number];

/** Deep-link allowlist; anything else falls back to NOTIFICATION_CENTER on the client. */
export const DESTINATIONS = [
  'HOME', 'DAILY_CHALLENGE', 'WEEKLY_CHALLENGE', 'FRIEND_REQUESTS', 'FRIEND_PROFILE', 'DUEL_DETAIL', 'DUEL_RESULT',
  'SEASON_OVERVIEW', 'SEASON_REWARDS', 'RANKED_DASHBOARD', 'ACHIEVEMENTS', 'REWARDS', 'NOTIFICATION_CENTER',
  'SUPPORT_TICKET',
] as const;
export type Destination = (typeof DESTINATIONS)[number];

export type Locale = 'en' | 'tr';

export interface CatalogEntry {
  category: Category;
  /** Engagement messages count against the daily/weekly reminder budget and respect quiet hours strictly. */
  engagement: boolean;
  destination: Destination;
  /** Payload key holding the entity id for the destination (duel id, friend public code…). */
  entityKey?: string;
  ttlSeconds: number;
  /** false = inbox only (in-app presentation preferred, e.g. achievements during gameplay). */
  push: boolean;
  version: number;
  text: Record<Locale, string>;
}

const HOUR = 3600;
const DAY = 24 * HOUR;

export const CATALOG = {
  FRIEND_REQUEST_RECEIVED: { category: 'social', engagement: false, destination: 'FRIEND_REQUESTS', ttlSeconds: 7 * DAY, push: true, version: 1,
    text: { en: 'New friend request!', tr: 'Yeni arkadaşlık isteği!' } },
  FRIEND_REQUEST_ACCEPTED: { category: 'social', engagement: false, destination: 'FRIEND_PROFILE', entityKey: 'public_code', ttlSeconds: 7 * DAY, push: true, version: 1,
    text: { en: 'You have a new friend!', tr: 'Yeni bir arkadaşın var!' } },
  DUEL_INVITE_RECEIVED: { category: 'duels', engagement: false, destination: 'DUEL_DETAIL', entityKey: 'duel_id', ttlSeconds: DAY, push: true, version: 1,
    text: { en: "You've been challenged!", tr: 'Sana meydan okudular!' } },
  DUEL_INVITE_ACCEPTED: { category: 'duels', engagement: false, destination: 'DUEL_DETAIL', entityKey: 'duel_id', ttlSeconds: DAY, push: true, version: 1,
    text: { en: 'Your duel is ready!', tr: 'Düellon hazır!' } },
  DUEL_OPPONENT_COMPLETED: { category: 'duels', engagement: false, destination: 'DUEL_DETAIL', entityKey: 'duel_id', ttlSeconds: DAY, push: true, version: 1,
    text: { en: 'Your opponent has finished. Your turn!', tr: 'Rakibin oyununu tamamladı. Sıra sende!' } },
  DUEL_RESULT_READY: { category: 'duels', engagement: false, destination: 'DUEL_RESULT', entityKey: 'duel_id', ttlSeconds: 3 * DAY, push: true, version: 1,
    text: { en: 'Your duel result is ready!', tr: 'Düello sonucun hazır!' } },
  DUEL_EXPIRING: { category: 'duels', engagement: false, destination: 'DUEL_DETAIL', entityKey: 'duel_id', ttlSeconds: 2 * HOUR, push: true, version: 1,
    text: { en: 'Your duel expires soon.', tr: 'Düellonun süresi yakında doluyor.' } },
  DAILY_CHALLENGE_AVAILABLE: { category: 'challenges', engagement: true, destination: 'DAILY_CHALLENGE', ttlSeconds: 12 * HOUR, push: true, version: 1,
    text: { en: 'A new daily challenge awaits!', tr: 'Yeni günlük görev seni bekliyor!' } },
  DAILY_CHALLENGE_INCOMPLETE: { category: 'challenges', engagement: true, destination: 'DAILY_CHALLENGE', ttlSeconds: 5 * HOUR, push: true, version: 1,
    text: { en: "Ready for today's reflex challenge?", tr: 'Bugünkü refleks görevine hazır mısın?' } },
  WEEKLY_CHALLENGE_AVAILABLE: { category: 'challenges', engagement: true, destination: 'WEEKLY_CHALLENGE', ttlSeconds: DAY, push: true, version: 1,
    text: { en: 'A new week, a new challenge!', tr: 'Yeni hafta, yeni meydan okuma!' } },
  WEEKLY_CHALLENGE_EXPIRING: { category: 'challenges', engagement: true, destination: 'WEEKLY_CHALLENGE', ttlSeconds: 6 * HOUR, push: true, version: 1,
    text: { en: 'Your weekly challenge ends soon.', tr: 'Haftalık görevin yakında sona eriyor.' } },
  DAILY_REWARD_AVAILABLE: { category: 'rewards', engagement: true, destination: 'REWARDS', ttlSeconds: 12 * HOUR, push: true, version: 1,
    text: { en: 'Your daily reward is ready!', tr: 'Günlük ödülün hazır!' } },
  REWARD_CLAIM_AVAILABLE: { category: 'rewards', engagement: false, destination: 'REWARDS', ttlSeconds: 3 * DAY, push: true, version: 1,
    text: { en: 'You have an unclaimed reward.', tr: 'Alınmayı bekleyen bir ödülün var.' } },
  SEASON_REWARD_AVAILABLE: { category: 'seasons', engagement: false, destination: 'SEASON_REWARDS', entityKey: 'season_id', ttlSeconds: 7 * DAY, push: true, version: 1,
    text: { en: 'Your season rewards are ready!', tr: 'Sezon ödüllerin hazır!' } },
  SEASON_STARTED: { category: 'seasons', engagement: true, destination: 'SEASON_OVERVIEW', entityKey: 'season_id', ttlSeconds: 2 * DAY, push: true, version: 1,
    text: { en: 'A new season has started!', tr: 'Yeni sezon başladı!' } },
  SEASON_ENDING: { category: 'seasons', engagement: true, destination: 'SEASON_OVERVIEW', entityKey: 'season_id', ttlSeconds: 12 * HOUR, push: true, version: 1,
    text: { en: 'The season ends soon!', tr: 'Sezon yakında sona eriyor!' } },
  RANK_PROMOTION: { category: 'seasons', engagement: false, destination: 'RANKED_DASHBOARD', ttlSeconds: 2 * DAY, push: true, version: 1,
    text: { en: 'Congratulations! You reached {league}.', tr: 'Tebrikler! {league} ligine yükseldin.' } },
  ACHIEVEMENT_UNLOCKED: { category: 'achievements', engagement: false, destination: 'ACHIEVEMENTS', ttlSeconds: DAY, push: false, version: 1,
    text: { en: 'New achievement unlocked!', tr: 'Yeni başarımın kilidi açıldı!' } },
  PERSONAL_RECORD_BROKEN: { category: 'achievements', engagement: false, destination: 'HOME', ttlSeconds: DAY, push: false, version: 1,
    text: { en: 'New personal record!', tr: 'Yeni kişisel rekor!' } },
  RETENTION_DAY_2: { category: 'reminders', engagement: true, destination: 'HOME', ttlSeconds: 12 * HOUR, push: true, version: 1,
    text: { en: 'Ready for another round?', tr: 'Yeni bir tura hazır mısın?' } },
  RETENTION_DAY_5: { category: 'reminders', engagement: true, destination: 'DAILY_CHALLENGE', ttlSeconds: 12 * HOUR, push: true, version: 1,
    text: { en: 'Put your reflexes to the test again!', tr: 'Reflekslerini yeniden test et!' } },
  RETENTION_DAY_10: { category: 'reminders', engagement: true, destination: 'HOME', ttlSeconds: 12 * HOUR, push: true, version: 1,
    text: { en: 'Your next challenge is waiting.', tr: 'Yeni meydan okuman seni bekliyor.' } },
  RETENTION_DAY_30: { category: 'reminders', engagement: true, destination: 'HOME', ttlSeconds: 12 * HOUR, push: true, version: 1,
    text: { en: "Ready to rediscover Reflex Rush?", tr: "Reflex Rush'ı yeniden keşfetmeye hazır mısın?" } },
  CAMPAIGN_ANNOUNCEMENT: { category: 'announcements', engagement: true, destination: 'HOME', ttlSeconds: 2 * DAY, push: true, version: 1,
    text: { en: '{body}', tr: '{body}' } },
  /** OS-43A: individual message from the support team (admin API). Inbox always; push follows the announcements preference. */
  SUPPORT_MESSAGE: { category: 'announcements', engagement: false, destination: 'NOTIFICATION_CENTER', ttlSeconds: 3 * DAY, push: true, version: 1,
    text: { en: '{body}', tr: '{body}' } },
  /** OS-45: support replied to / resolved one of the player's tickets. Opens the ticket conversation. */
  SUPPORT_TICKET_REPLY: { category: 'announcements', engagement: false, destination: 'SUPPORT_TICKET', entityKey: 'ticket_id', ttlSeconds: 7 * DAY, push: true, version: 1,
    text: { en: 'Support replied to your request.', tr: 'Destek ekibi talebine yanıt verdi.' } },
  SUPPORT_TICKET_RESOLVED: { category: 'announcements', engagement: false, destination: 'SUPPORT_TICKET', entityKey: 'ticket_id', ttlSeconds: 7 * DAY, push: true, version: 1,
    text: { en: 'Your support request was resolved.', tr: 'Destek talebin çözüldü.' } },
} as const satisfies Record<string, CatalogEntry>;

/** Types whose title/body come from per-locale payload fields (title_en, body_en, title_tr, body_tr). */
export const FREE_TEXT_TYPES: readonly string[] = ['CAMPAIGN_ANNOUNCEMENT', 'SUPPORT_MESSAGE'];

export function localizedParams(type: string, locale: Locale, payload: Record<string, unknown>): Record<string, unknown> {
  if (!FREE_TEXT_TYPES.includes(type)) return {};
  return { title: payload[`title_${locale}`], body: payload[`body_${locale}`] };
}

export type NotificationType = keyof typeof CATALOG;

/** Kinds written by pre-OS-40 domain code (social/duels/seasons notify()) → catalog type. null = inbox only. */
export const LEGACY_KINDS: Record<string, NotificationType | null> = {
  friend_request: 'FRIEND_REQUEST_RECEIVED',
  friend_accepted: 'FRIEND_REQUEST_ACCEPTED',
  DUEL_INVITED: 'DUEL_INVITE_RECEIVED',
  DUEL_REMATCH_INVITED: 'DUEL_INVITE_RECEIVED',
  DUEL_ACCEPTED: 'DUEL_INVITE_ACCEPTED',
  DUEL_DECLINED: null,
  DUEL_OPPONENT_COMPLETED: 'DUEL_OPPONENT_COMPLETED',
  DUEL_COMPLETED: 'DUEL_RESULT_READY',
  DUEL_EXPIRING: 'DUEL_EXPIRING',
  SEASON_STARTED: 'SEASON_STARTED',
  SEASON_ENDING: 'SEASON_ENDING',
  SEASON_COMPLETED: null,
  SEASON_REWARD_GRANTED: 'SEASON_REWARD_AVAILABLE',
};

export function catalogType(kind: string): NotificationType | null {
  if (kind in CATALOG) return kind as NotificationType;
  return LEGACY_KINDS[kind] ?? null;
}

export function categoryOf(kind: string): Category {
  const type = catalogType(kind);
  if (type) return CATALOG[type].category;
  if (kind.startsWith('DUEL_')) return 'duels';
  if (kind.startsWith('SEASON_')) return 'seasons';
  return 'social';
}

export function normalizeLocale(value: unknown): Locale {
  return typeof value === 'string' && value.toLowerCase().startsWith('tr') ? 'tr' : 'en';
}

/** Renders title/body for a locale. Placeholders only take sanitized, length-limited payload strings. */
export function render(type: NotificationType, locale: Locale, params: Record<string, unknown> = {},
    template?: string): { title: string; body: string } {
  // template: a published OS-43E.1 override, already validated to use only this type's placeholders.
  const body = (template ?? CATALOG[type].text[locale]).replace(/\{(\w+)\}/g, (_match, key: string) => {
    const value = params[key];
    return typeof value === 'string' || typeof value === 'number' ? String(value).slice(0, 160) : '';
  });
  const title = typeof params.title === 'string' && FREE_TEXT_TYPES.includes(type) ? params.title.slice(0, 80) : 'Reflex Rush';
  return { title, body };
}

/** Wire payload for FCM data + deep links: `{version:"1", notification_id, type, destination, entity_id}`. */
export function deepLink(type: NotificationType, notificationId: string | null, payload: Record<string, unknown>) {
  const entry: CatalogEntry = CATALOG[type];
  const entity = entry.entityKey ? payload[entry.entityKey] : undefined;
  return {
    version: '1',
    notification_id: notificationId ?? '',
    type,
    destination: type === 'CAMPAIGN_ANNOUNCEMENT' && (DESTINATIONS as readonly unknown[]).includes(payload.destination)
      ? payload.destination as Destination : entry.destination,
    entity_id: typeof entity === 'string' || typeof entity === 'number' ? String(entity).slice(0, 64) : '',
  };
}

/** Pretty league name for RANK_PROMOTION (ids are lowercase). */
export function leagueName(id: string, locale: Locale): string {
  const names: Record<string, [string, string]> = {
    bronze: ['Bronze', 'Bronz'], silver: ['Silver', 'Gümüş'], gold: ['Gold', 'Altın'], platinum: ['Platinum', 'Platin'],
    diamond: ['Diamond', 'Elmas'], master: ['Master', 'Usta'], legend: ['Legend', 'Efsane'],
  };
  const pair = names[id];
  return pair ? pair[locale === 'tr' ? 1 : 0] : id;
}
