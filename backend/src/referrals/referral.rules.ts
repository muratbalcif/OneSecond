/** OS-51 invite rewards. The server is the only place SC is granted. */
export const INVITER_REWARD_SC = 100;
export const INVITEE_REWARD_SC = 300;
/** shortcut: lifetime cap limits farming with throwaway guest installs; add device/attestation checks if abuse shows up. */
export const MAX_REWARDED_INVITES = 20;
/** Only new players can redeem, so existing players cannot trade codes for SC. */
export const REDEEM_WINDOW_DAYS = 7;

export function normalizeCode(raw: unknown): string {
  const code = typeof raw === 'string' ? raw.trim().toUpperCase() : '';
  return /^[A-Z0-9-]{4,16}$/.test(code) ? code : '';
}

export function withinRedeemWindow(createdAt: Date, now: Date): boolean {
  return now.getTime() - createdAt.getTime() <= REDEEM_WINDOW_DAYS * 86_400_000;
}
