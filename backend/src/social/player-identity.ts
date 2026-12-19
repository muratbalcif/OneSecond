import { Prisma } from '@prisma/client';
import { levelFor } from '../leaderboards/leaderboards.service';

/**
 * OS-44: one public identity for every social surface (friends, requests, search, duels, quick match).
 * The internal player id is the relationship key; username (login handle and public name), nickname (guests only)
 * and public code (friend code) are separate fields. Never exposes e-mail, Firebase UID or credentials.
 */
export const PUBLIC_PLAYER_SELECT = {
  id: true, publicCode: true,
  profile: {
    select: {
      displayName: true, avatarId: true, country: true, publicProfile: true,
      showOnlineStatus: true, showCountry: true, showPublicStats: true, duelInvites: true, friendRequests: true,
    },
  },
  credential: { select: { username: true } },
  progression: { select: { snapshot: true } },
  rankedRating: {
    select: {
      ratingPoints: true, league: true, highestLeague: true, totalMatches: true, bestScore: true,
      totalCorrectAnswers: true, totalIncorrectAnswers: true, totalTimeouts: true,
    },
  },
} satisfies Prisma.PlayerSelect;
export type PublicPlayer = Prisma.PlayerGetPayload<{ select: typeof PUBLIC_PLAYER_SELECT }>;

function xpFrom(snapshot: unknown): number {
  if (!snapshot || typeof snapshot !== 'object' || Array.isArray(snapshot)) return 0;
  const profile = (snapshot as { profile?: { total_xp?: unknown } }).profile;
  return typeof profile?.total_xp === 'number' ? profile.total_xp : 0;
}

/** Display label: username, else a guest's nickname, else friend code. Always non-empty for a real player. */
export function playerName(player: { publicCode: string; profile?: { displayName: string | null } | null; credential?: { username: string } | null }): string {
  return player.credential?.username || player.profile?.displayName?.trim() || player.publicCode;
}

/** Shared public profile DTO. `display_name` is the resolved label so pre-OS-44 clients stop showing "Anonymous". */
export function presentPlayer(player: PublicPlayer) {
  const showCountry = player.profile?.showCountry !== false;
  const showStats = player.profile?.showPublicStats !== false;
  const name = playerName(player);
  return {
    id: player.id,
    player_id: player.id,
    public_code: player.publicCode,
    publicCode: player.publicCode,
    username: player.credential?.username ?? null,
    display_name: name,
    displayName: name,
    nickname: player.profile?.displayName?.trim() || null,
    avatar_id: player.profile?.avatarId ?? 'avatar_default',
    avatarId: player.profile?.avatarId ?? 'avatar_default',
    country: showCountry ? (player.profile?.country ?? null) : null,
    level: levelFor(xpFrom(player.progression?.snapshot)),
    league: showStats ? (player.rankedRating?.league ?? 'bronze') : null,
    rating_points: showStats ? (player.rankedRating?.ratingPoints ?? 0) : null,
    is_bot: false,
  };
}

const CODE_BODY = /^[A-HJ-NP-Z2-9]{6}$/;

/**
 * Normalizes what a player types or pastes into the single search field.
 * - Friend code: "OS-ABC234", "os abc234", "OSABC234", "ABC234", or a pasted share text containing OS-ABC234.
 * - "@name": username only; the app sends this, codes stay for older releases.
 * - Username: 3–20 letters/digits/underscore, matched case-insensitively against the login handle.
 */
export function parseSearchQuery(raw: string): { code: string | null; username: string | null; text: string } {
  const text = raw.normalize('NFC').replace(/\s+/g, ' ').trim().slice(0, 120);
  const usernameOnly = text.startsWith('@');
  const embedded = usernameOnly ? null : /\bOS[\s_-]*([A-Z0-9]{6})\b/i.exec(text);
  let code: string | null = null;
  if (embedded && CODE_BODY.test(embedded[1]!.toUpperCase())) code = `OS-${embedded[1]!.toUpperCase()}`;
  else if (!usernameOnly && CODE_BODY.test(text.toUpperCase())) code = `OS-${text.toUpperCase()}`;
  const handle = text.replace(/^@/, '');
  const username = /^[A-Za-z0-9_]{3,20}$/.test(handle) ? handle.toLowerCase() : null;
  return { code, username, text };
}

/** Canonical code from any accepted friend-code spelling, or null. */
export function normalizeFriendCode(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const compact = raw.toUpperCase().replace(/[\s_-]/g, '');
  const body = compact.startsWith('OS') && compact.length === 8 ? compact.slice(2) : compact;
  return CODE_BODY.test(body) ? `OS-${body}` : null;
}
