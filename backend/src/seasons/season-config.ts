import { LEAGUES } from '../ranked/leagues';

/** Soft reset: new_season_rp = floor(previous_final_rp * factor). */
export const SEASON_RESET = {
  version: 1,
  factor: 0.6,
} as const;

export const SEASON_REWARDS = {
  version: 1,
  minVerifiedMatches: 10,
  byLeague: {
    bronze: { sc: 100, cosmetics: ['season_01_participant_badge'] },
    silver: { sc: 250, cosmetics: ['season_01_silver_badge'] },
    gold: { sc: 500, cosmetics: ['season_01_gold_frame'] },
    platinum: { sc: 750, cosmetics: ['season_01_platinum_avatar'] },
    diamond: { sc: 1000, cosmetics: ['season_01_diamond_title'] },
    master: { sc: 1500, cosmetics: ['season_01_master_frame'] },
    legend: { sc: 2500, cosmetics: [
      'season_01_legend_frame',
      'season_01_legend_avatar',
      'season_01_legend_title',
    ] },
  },
} as const;

export const SEASON_DEFAULTS = {
  durationDays: 30,
  codePrefix: 'season_',
  titleKeyPrefix: 'OS24_SEASON_TITLE_',
  descriptionKeyPrefix: 'OS24_SEASON_DESC_',
} as const;

export function softResetRp(previousFinalRp: number, factor = SEASON_RESET.factor): number {
  return Math.max(0, Math.floor(Math.max(0, previousFinalRp) * factor));
}

export function rewardForLeague(league: string, seasonCode = 'season_01') {
  const key = league as keyof typeof SEASON_REWARDS.byLeague;
  const base = SEASON_REWARDS.byLeague[key] ?? SEASON_REWARDS.byLeague.bronze;
  // Reward config v1 ships season_01 catalog IDs. Later seasons keep these IDs until
  // matching CosmeticCatalogItem rows are added for the new season code.
  const cosmetics = seasonCode === 'season_01' || SEASON_REWARDS.version === 1
    ? [...base.cosmetics]
    : base.cosmetics.map((id) => id.replace(/^season_01/, seasonCode));
  return { sc: base.sc, cosmetics: [...cosmetics], league };
}

export function leagueLadder() {
  return LEAGUES.map((entry) => ({
    id: entry.id, name_key: entry.name_key, min_rp: entry.min_rp, max_rp: entry.max_rp,
  }));
}
