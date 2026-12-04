/** Central friends limits for OS-22. */
export const FRIEND_LIMITS = {
  maxFriends: 100,
  maxOutgoingPending: 20,
  maxDailyRequests: 30,
  declineCooldownHours: 24,
  requestTtlDays: 7,
  presenceHeartbeatSec: 30,
  presenceTtlSec: 90,
} as const;
