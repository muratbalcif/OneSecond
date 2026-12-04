/** Central OS-23 duel invitation and concurrency limits. */
export const DUEL_LIMITS = {
  inviteTtlHours: 24,
  playTtlHours: 24,
  maxActivePerPlayer: 10,
  maxDailyOutgoingInvites: 20,
  maxActivePerPair: 1,
  declineCooldownMinutes: 30,
  rounds: 10,
} as const;
