/** Central online daily reward configuration (SC). Practice never grants these. */
export const DAILY_COMPLETION_SC = 50;

export const DAILY_STREAK_MILESTONES: readonly { streak: number; sc: number; claim_id: string }[] = [
  { streak: 3, sc: 50, claim_id: 'streak:3' },
  { streak: 7, sc: 150, claim_id: 'streak:7' },
  { streak: 14, sc: 300, claim_id: 'streak:14' },
  { streak: 30, sc: 750, claim_id: 'streak:30' },
] as const;

type Milestone = { streak: number; sc: number; claim_id: string };

export function nextMilestone(currentStreak: number, milestones: readonly Milestone[] = DAILY_STREAK_MILESTONES): { streak: number; sc: number } | null {
  for (const milestone of milestones) {
    if (currentStreak < milestone.streak) return { streak: milestone.streak, sc: milestone.sc };
  }
  return null;
}

export function milestonesReached(previousStreak: number, newStreak: number, milestones: readonly Milestone[] = DAILY_STREAK_MILESTONES) {
  return milestones.filter((entry) => previousStreak < entry.streak && newStreak >= entry.streak);
}
