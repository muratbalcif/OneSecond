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

export function softResetRp(previousFinalRp: number, factor: number = SEASON_RESET.factor): number {
  return Math.max(0, Math.floor(Math.max(0, previousFinalRp) * factor));
}

export interface SeasonRules {
  minVerifiedMatches: number;
  resetFactor: number;
  byLeague: Record<string, { sc: number; cosmetics: readonly string[] }>;
  /** True when the season stores its own rules (OS-43A); false = season-config.ts defaults. */
  custom: boolean;
}

export const DEFAULT_SEASON_RULES: SeasonRules = {
  minVerifiedMatches: SEASON_REWARDS.minVerifiedMatches,
  resetFactor: SEASON_RESET.factor,
  byLeague: SEASON_REWARDS.byLeague,
  custom: false,
};

/** Upper bounds keep an admin typo from becoming an economy incident. */
export const SEASON_RULE_LIMITS = { maxMinMatches: 200, maxScPerLeague: 10_000, maxCosmeticsPerLeague: 5 } as const;

/** Stored shape: { min_verified_matches, reset_factor, rewards: { <league>: { sc, cosmetics[] } } }. */
export function rulesFor(season: { rulesConfig?: unknown } | null | undefined): SeasonRules {
  const raw = season?.rulesConfig;
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return DEFAULT_SEASON_RULES;
  const value = raw as { min_verified_matches?: number; reset_factor?: number; rewards?: Record<string, { sc: number; cosmetics: string[] }> };
  return {
    minVerifiedMatches: value.min_verified_matches ?? DEFAULT_SEASON_RULES.minVerifiedMatches,
    resetFactor: value.reset_factor ?? DEFAULT_SEASON_RULES.resetFactor,
    byLeague: value.rewards ?? DEFAULT_SEASON_RULES.byLeague,
    custom: true,
  };
}

export function validateSeasonRules(raw: unknown): string[] {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return ['RULES_NOT_OBJECT'];
  const value = raw as Record<string, unknown>;
  const errors: string[] = [];
  for (const key of Object.keys(value)) if (!['min_verified_matches', 'reset_factor', 'rewards'].includes(key)) errors.push(`UNKNOWN_FIELD:${key}`);
  const min = value.min_verified_matches;
  if (min !== undefined && (!Number.isInteger(min) || (min as number) < 1 || (min as number) > SEASON_RULE_LIMITS.maxMinMatches)) errors.push('MIN_VERIFIED_MATCHES_RANGE');
  const factor = value.reset_factor;
  if (factor !== undefined && (typeof factor !== 'number' || factor < 0 || factor > 1)) errors.push('RESET_FACTOR_RANGE');
  const rewards = value.rewards;
  if (rewards !== undefined) {
    if (!rewards || typeof rewards !== 'object' || Array.isArray(rewards)) errors.push('REWARDS_NOT_OBJECT');
    else {
      const leagues = LEAGUES.map((league) => league.id as string);
      for (const league of leagues) if (!(league in rewards)) errors.push(`REWARD_TIER_MISSING:${league}`);
      for (const [league, tier] of Object.entries(rewards as Record<string, unknown>)) {
        if (!leagues.includes(league)) { errors.push(`UNKNOWN_LEAGUE:${league}`); continue; }
        const t = tier as { sc?: unknown; cosmetics?: unknown };
        if (!Number.isInteger(t?.sc) || (t.sc as number) < 0 || (t.sc as number) > SEASON_RULE_LIMITS.maxScPerLeague) errors.push(`${league}:SC_RANGE`);
        if (!Array.isArray(t?.cosmetics) || t.cosmetics.length > SEASON_RULE_LIMITS.maxCosmeticsPerLeague
          || !t.cosmetics.every((id) => typeof id === 'string' && /^[a-z0-9_]{3,64}$/.test(id))) errors.push(`${league}:COSMETICS_INVALID`);
      }
    }
  }
  return errors;
}

export function rewardForLeague(league: string, seasonCode = 'season_01', rules: SeasonRules = DEFAULT_SEASON_RULES) {
  if (rules.custom) {
    const tier = rules.byLeague[league] ?? rules.byLeague.bronze ?? { sc: 0, cosmetics: [] };
    return { sc: tier.sc, cosmetics: [...tier.cosmetics], league };
  }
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
