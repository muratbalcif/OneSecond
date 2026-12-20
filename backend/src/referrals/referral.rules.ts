import { normalizeFriendCode } from '../social/player-identity';

/** OS-51 invite rewards. The server is the only place SC is granted. */
export const INVITER_REWARD_SC = 100;
export const INVITEE_REWARD_SC = 300;
/** shortcut: lifetime cap limits farming with throwaway guest installs; add device/attestation checks if abuse shows up. */
export const MAX_REWARDED_INVITES = 20;
/** Only new players can redeem, so existing players cannot trade codes for SC. */
export const REDEEM_WINDOW_DAYS = 7;

/** Accepts "K7M2QX" as well as the stored "OS-K7M2QX". */
export function normalizeCode(raw: unknown): string {
  return normalizeFriendCode(raw) ?? '';
}

export function withinRedeemWindow(createdAt: Date, now: Date): boolean {
  return now.getTime() - createdAt.getTime() <= REDEEM_WINDOW_DAYS * 86_400_000;
}
