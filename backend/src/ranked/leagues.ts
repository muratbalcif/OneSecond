import { RANKED_ROUND_COUNT, RANKED_SESSION_DURATION_MS, rankedRulesetPublic } from '../competitive-runs/catalog';

export const FORMULA_VERSION = 1;
/** @deprecated use RANKED_SESSION_DURATION_MS — envelope for multi-game catalog */
export const RANKED_DURATION_MS = RANKED_SESSION_DURATION_MS;
export { RANKED_ROUND_COUNT, RANKED_SESSION_DURATION_MS };

export interface LeagueDefinition {
  id: string;
  name_key: string;
  min_rp: number;
  max_rp: number | null;
  gain_factor: number;
  loss_factor: number;
}

export const LEAGUES: readonly LeagueDefinition[] = [
  { id: 'bronze', name_key: 'OS20_LEAGUE_BRONZE', min_rp: 0, max_rp: 499, gain_factor: 1.0, loss_factor: 0.85 },
  { id: 'silver', name_key: 'OS20_LEAGUE_SILVER', min_rp: 500, max_rp: 999, gain_factor: 0.95, loss_factor: 0.9 },
  { id: 'gold', name_key: 'OS20_LEAGUE_GOLD', min_rp: 1000, max_rp: 1749, gain_factor: 0.9, loss_factor: 1.0 },
  { id: 'platinum', name_key: 'OS20_LEAGUE_PLATINUM', min_rp: 1750, max_rp: 2499, gain_factor: 0.85, loss_factor: 1.05 },
  { id: 'diamond', name_key: 'OS20_LEAGUE_DIAMOND', min_rp: 2500, max_rp: 3499, gain_factor: 0.8, loss_factor: 1.1 },
  { id: 'master', name_key: 'OS20_LEAGUE_MASTER', min_rp: 3500, max_rp: 4999, gain_factor: 0.75, loss_factor: 1.15 },
  { id: 'legend', name_key: 'OS20_LEAGUE_LEGEND', min_rp: 5000, max_rp: null, gain_factor: 0.7, loss_factor: 1.2 },
] as const;

const BASE_DELTA: Record<number, number> = {
  0: -35, 1: -32, 2: -28, 3: -24, 4: -16, 5: -12, 6: 0, 7: 8, 8: 20, 9: 28, 10: 42,
};

export function leagueFor(rp: number): LeagueDefinition {
  const points = Math.max(0, Math.floor(rp));
  for (let i = LEAGUES.length - 1; i >= 0; i -= 1) {
    const league = LEAGUES[i]!;
    if (points >= league.min_rp) return league;
  }
  return LEAGUES[0]!;
}

export function nextLeague(current: LeagueDefinition): LeagueDefinition | null {
  const index = LEAGUES.findIndex((entry) => entry.id === current.id);
  return index >= 0 && index < LEAGUES.length - 1 ? LEAGUES[index + 1]! : null;
}

export function progressTowardNext(rp: number): { current: LeagueDefinition; next: LeagueDefinition | null; earned: number; required: number } {
  const current = leagueFor(rp);
  const next = nextLeague(current);
  if (!next) {
    return { current, next: null, earned: Math.max(0, rp - current.min_rp), required: 1 };
  }
  const span = next.min_rp - current.min_rp;
  return {
    current,
    next,
    earned: Math.max(0, rp - current.min_rp),
    required: Math.max(1, span),
  };
}

export interface MatchStats {
  correct: number;
  incorrect: number;
  timeouts: number;
  average_reaction_ms: number | null;
  reaction_sum_ms: number;
  reaction_samples: number;
  accuracy: number;
  duration_ms: number;
}

/** Deterministic RP delta for formula v1. Never trusts client-supplied RP. */
export function computeRatingDelta(stats: MatchStats, currentRp: number): {
  delta: number;
  previous_league: string;
  new_league: string;
  new_rating: number;
  formula_version: number;
} {
  const correct = Math.max(0, Math.min(10, Math.floor(stats.correct)));
  const previous = leagueFor(currentRp);
  let delta = BASE_DELTA[correct] ?? -35;

  if (stats.average_reaction_ms != null && stats.duration_ms > 0) {
    const ratio = stats.average_reaction_ms / stats.duration_ms;
    if (ratio < 0.35) delta += 6;
    else if (ratio < 0.5) delta += 3;
    else if (ratio > 0.75) delta -= 3;
  }
  delta -= Math.min(5, Math.max(0, stats.timeouts));

  const scaled = delta >= 0
    ? Math.round(delta * previous.gain_factor)
    : Math.round(delta * previous.loss_factor);

  const newRating = Math.max(0, currentRp + scaled);
  const next = leagueFor(newRating);
  return {
    delta: newRating - currentRp,
    previous_league: previous.id,
    new_league: next.id,
    new_rating: newRating,
    formula_version: FORMULA_VERSION,
  };
}

export function rankedRuleset() {
  return {
    ...rankedRulesetPublic(),
    formula_version: FORMULA_VERSION,
    mode_id: 'ranked',
    duration_ms: RANKED_SESSION_DURATION_MS,
    capability_partition: 'one_handed',
    assistance_partition: 'standard',
    leagues: LEAGUES.map((league) => ({
      id: league.id,
      name_key: league.name_key,
      min_rp: league.min_rp,
      max_rp: league.max_rp,
    })),
  };
}
