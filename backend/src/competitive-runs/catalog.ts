import { createHash } from 'node:crypto';

export function catalogSha256(value: string): string {
  return createHash('sha256').update(value, 'utf8').digest('hex');
}

export const RANKED_CATALOG_VERSION = 2;
export const RANKED_ROUND_COUNT = 10;
/** Session envelope: per-round duration never exceeds this. */
export const RANKED_SESSION_DURATION_MS = 3000;
export const ABANDON_PENALTY_RP = 15;
export const NETWORK_GRACE_MS = 10 * 60_000;

export type InputKind = 'tap' | 'choice' | 'swipe' | 'none';

export interface GameContract {
  id: string;
  input_kind: InputKind;
  duration_ms: number;
  /** Soft reaction ceiling as fraction of duration (suspicious if faster). */
  min_human_reaction_ms: number;
  prompt_key: string;
}

/** Only games with portable SHA-256 challenge contracts. */
export const RANKED_CATALOG: readonly GameContract[] = [
  { id: 'tap_target', input_kind: 'tap', duration_ms: 2000, min_human_reaction_ms: 80, prompt_key: 'TARGET_TAP' },
  { id: 'color_choice', input_kind: 'choice', duration_ms: 2500, min_human_reaction_ms: 120, prompt_key: 'CHOOSE_COLOR' },
  { id: 'odd_shape', input_kind: 'choice', duration_ms: 2500, min_human_reaction_ms: 140, prompt_key: 'CHOOSE_ODD' },
  { id: 'largest_shape', input_kind: 'choice', duration_ms: 2500, min_human_reaction_ms: 140, prompt_key: 'CHOOSE_LARGEST' },
  { id: 'smallest_shape', input_kind: 'choice', duration_ms: 2500, min_human_reaction_ms: 140, prompt_key: 'CHOOSE_SMALLEST' },
  { id: 'missing_number', input_kind: 'choice', duration_ms: 3000, min_human_reaction_ms: 160, prompt_key: 'FIND_MISSING_NUMBER' },
  { id: 'swipe_direction', input_kind: 'swipe', duration_ms: 2000, min_human_reaction_ms: 100, prompt_key: 'SWIPE_DIRECTION' },
  { id: 'quick_math', input_kind: 'choice', duration_ms: 3000, min_human_reaction_ms: 180, prompt_key: 'QUICK_MATH' },
  { id: 'color_conflict', input_kind: 'choice', duration_ms: 2500, min_human_reaction_ms: 160, prompt_key: 'CHOOSE_TEXT_COLOR' },
  { id: 'dont_tap', input_kind: 'none', duration_ms: 2000, min_human_reaction_ms: 0, prompt_key: 'DONT_TAP' },
] as const;

export const RANKED_GAME_IDS: readonly string[] = RANKED_CATALOG.map((game) => game.id);

/**
 * Full catalog: every registered game two players can be compared in. Scoring, evidence and `ruleset_version` stay
 * the same; a run stores `catalog: 3` when it was issued with it, and is always graded with the catalog it stored.
 * The server fixes game order, seed (challenge digest), round time and the answer code; the client renders the game
 * from that digest and answers with the code. Rows: id, shortest round, shortest round at Hard/Expert, human floor.
 * Mirrors RankedCatalog.FULL_ROWS in Godot (`tests/game_availability.gd` compares both files). Append only: the
 * position is part of the round order. Left out, with the reason, in RankedCatalog.INCOMPATIBLE.
 */
export const FULL_CATALOG_VERSION = 3;
const FULL_ROWS: readonly (readonly [string, number, number, number])[] = [
  ['reverse_swipe', 1000, 1000, 140], ['moving_target', 1000, 1000, 140], ['perfect_timing', 1000, 1000, 140],
  ['color_memory', 1000, 1000, 140], ['number_memory', 1000, 1000, 140], ['double_tap', 1000, 1000, 140],
  ['count_objects', 1000, 1000, 140], ['find_pair', 1000, 1000, 140], ['arrow_hunt', 1000, 1000, 140],
  ['escape_gap', 1000, 1000, 140], ['hold_release', 1000, 1000, 140], ['drag_to_target', 1000, 1000, 140],
  ['dodge_obstacle', 1000, 1000, 140], ['sequence_tap', 1000, 1000, 140], ['mirror_match', 1000, 1000, 140],
  ['missing_piece', 1000, 1000, 140], ['gravity_switch', 1000, 1000, 140], ['flash_target', 1000, 1000, 140],
  ['rule_switch', 1000, 1000, 140], ['biggest_number', 1000, 1000, 140], ['even_odd', 1000, 1000, 140],
  ['true_false', 1000, 1000, 140], ['shadow_match', 1000, 1000, 140], ['which_changed', 1000, 1000, 140],
  ['count_flashes', 1000, 1000, 140], ['follow_the_eyes', 1000, 1000, 140], ['sort_left_right', 1000, 1000, 140],
  ['opposite_color_side', 1000, 1000, 140], ['stop_the_bar', 1000, 1000, 140], ['catch_falling', 1000, 1000, 140],
  ['word_color_match', 1000, 1000, 140], ['math_chain', 3000, 3000, 140], ['symbol_decoder', 3000, 3000, 140],
  ['missing_pattern', 2000, 2000, 140], ['double_rule', 2000, 2000, 140], ['logic_grid', 3000, 3000, 140],
  ['visual_trap', 1000, 1000, 140], ['memory_grid', 2000, 2000, 480], ['path_memory', 3000, 3000, 480],
  ['reverse_memory', 3000, 3000, 480], ['number_hunt', 3000, 3000, 480], ['rotating_shapes', 2000, 2000, 140],
  ['fake_target', 1000, 1000, 140], ['target_sequence', 2000, 2000, 320], ['dual_focus', 3000, 3000, 160],
  ['precision_stop', 2000, 2000, 140], ['more_dots', 1000, 1000, 140], ['spot_difference', 1000, 2000, 140],
  ['hidden_objects', 2000, 3000, 400], ['tangled_lines', 1000, 2000, 140], ['multi_tracker', 3000, 3000, 160],
  ['pop_all', 1000, 2000, 400], ['alternating_targets', 1000, 3000, 640], ['rhythm_tap', 3000, 3000, 480],
  ['swipe_combo', 2000, 3000, 400], ['trace_path', 2000, 3000, 480], ['dice_total', 1000, 2000, 140],
  ['closest_number', 1000, 1000, 140], ['make_sum', 2000, 3000, 160], ['balance_scale', 1000, 3000, 140],
  ['gear_train', 1000, 2000, 140], ['turn_compass', 1000, 2000, 140], ['map_route', 1000, 3000, 140],
  ['block_count', 1000, 2000, 140], ['missing_object', 1000, 1000, 140], ['linked_memory', 1000, 1000, 140],
];
const FULL_GAMES: readonly GameContract[] = [
  ...RANKED_CATALOG,
  ...FULL_ROWS.map(([id, , , human]): GameContract => ({
    id, input_kind: 'choice', duration_ms: RANKED_SESSION_DURATION_MS, min_human_reaction_ms: human,
    prompt_key: `GAME_${id.toUpperCase()}`,
  })),
];
export const FULL_GAME_IDS: readonly string[] = FULL_GAMES.map((game) => game.id);

/** Games of a stored catalog version; anything but 3 is the original ten. */
export function catalogGames(catalog?: number): readonly string[] {
  return catalog === FULL_CATALOG_VERSION ? FULL_GAME_IDS : RANKED_GAME_IDS;
}

export function contractFor(id: string): GameContract | undefined {
  return FULL_GAMES.find((game) => game.id === id);
}

function hexSlice(digest: string, start: number, length: number): number {
  return Number.parseInt(digest.slice(start, start + length), 16);
}

/** Deterministic round order: the given games (default: the original ten), shuffled by seed, each once. */
export function rankedRoundOrder(seed: string, games: readonly string[] = RANKED_GAME_IDS): string[] {
  const items = FULL_GAMES.map((game, index) => ({
    id: game.id,
    key: catalogSha256(`${seed}:order:${index}`),
  }));
  items.sort((a, b) => (a.key < b.key ? -1 : a.key > b.key ? 1 : a.id.localeCompare(b.id)));
  return items.map((item) => item.id).filter((id) => games.includes(id));
}

export interface RoundChallenge {
  round_id: number;
  microgame_id: string;
  duration_ms: number;
  input_kind: InputKind;
  prompt_key: string;
  challenge_digest: string;
  /** Expected discrete answer: choice 0-3, swipe 0-3, or -1 for tap/none. */
  expected: number;
  /** Tap geometry when input_kind=tap. */
  x?: number;
  y?: number;
  radius?: number;
  /** Display payload for choice/math games. */
  labels?: string[];
  expression?: string;
}

export function rankedChallenge(seed: string, roundId: number, games?: readonly string[], durationLimit?: number,
  exactDuration?: number): RoundChallenge {
  const order = rankedRoundOrder(seed, games);
  const microgame_id = order[(roundId - 1) % order.length]!;
  const base = contractFor(microgame_id)!;
  const contract = exactDuration ? {...base,duration_ms:exactDuration}
    : durationLimit ? {...base,duration_ms:Math.min(base.duration_ms,durationLimit)} : base;
  const digest = catalogSha256(`${seed}:${roundId}:${microgame_id}`);

  if (microgame_id === 'tap_target') {
    const x = 200 + hexSlice(digest, 0, 4) % 601;
    const y = 200 + hexSlice(digest, 4, 4) % 601;
    const radius = 120;
    return {
      round_id: roundId, microgame_id, duration_ms: contract.duration_ms, input_kind: 'tap',
      prompt_key: contract.prompt_key, expected: -1, x, y, radius,
      challenge_digest: catalogSha256(`${seed}:${roundId}:${microgame_id}:${x}:${y}:${radius}`),
    };
  }

  if (microgame_id === 'dont_tap') {
    return {
      round_id: roundId, microgame_id, duration_ms: contract.duration_ms, input_kind: 'none',
      prompt_key: contract.prompt_key, expected: -1,
      challenge_digest: catalogSha256(`${seed}:${roundId}:${microgame_id}:hold`),
    };
  }

  if (microgame_id === 'swipe_direction') {
    const expected = hexSlice(digest, 0, 2) % 4;
    const labels = ['UP', 'DOWN', 'LEFT', 'RIGHT'];
    return {
      round_id: roundId, microgame_id, duration_ms: contract.duration_ms, input_kind: 'swipe',
      prompt_key: contract.prompt_key, expected, labels: [labels[expected]!],
      challenge_digest: catalogSha256(`${seed}:${roundId}:${microgame_id}:${expected}`),
    };
  }

  if (microgame_id === 'quick_math') {
    const op = hexSlice(digest, 0, 2) % 3;
    let a = 2 + (hexSlice(digest, 2, 2) % 8);
    let b = 1 + (hexSlice(digest, 4, 2) % 6);
    let answer = a + b;
    let symbol = '+';
    if (op === 1) {
      if (a < b) [a, b] = [b, a];
      answer = a - b;
      symbol = '−';
    } else if (op === 2) {
      a = 2 + (hexSlice(digest, 2, 2) % 4);
      b = 2 + (hexSlice(digest, 4, 2) % 4);
      answer = a * b;
      symbol = '×';
    }
    const expected = hexSlice(digest, 6, 2) % 4;
    const labels = buildChoiceLabels(answer, expected, digest);
    return {
      round_id: roundId, microgame_id, duration_ms: contract.duration_ms, input_kind: 'choice',
      prompt_key: contract.prompt_key, expected, labels, expression: `${a} ${symbol} ${b}`,
      challenge_digest: catalogSha256(`${seed}:${roundId}:${microgame_id}:${expected}:${answer}:${labels.join(',')}`),
    };
  }

  if (microgame_id === 'missing_number') {
    const step = 1 + (hexSlice(digest, 0, 2) % 3);
    const first = 1 + (hexSlice(digest, 2, 2) % 6);
    const missing = 1 + (hexSlice(digest, 4, 2) % 2);
    const answer = first + missing * step;
    const expected = hexSlice(digest, 6, 2) % 4;
    const labels = buildChoiceLabels(answer, expected, digest);
    return {
      round_id: roundId, microgame_id, duration_ms: contract.duration_ms, input_kind: 'choice',
      prompt_key: contract.prompt_key, expected, labels,
      challenge_digest: catalogSha256(`${seed}:${roundId}:${microgame_id}:${expected}:${answer}:${labels.join(',')}`),
    };
  }

  // Discrete 4-choice shape/color games share the same answer encoding.
  const expected = hexSlice(digest, 0, 2) % 4;
  const labels = ['A', 'B', 'C', 'D'];
  return {
    round_id: roundId, microgame_id, duration_ms: contract.duration_ms, input_kind: 'choice',
    prompt_key: contract.prompt_key, expected, labels,
    challenge_digest: catalogSha256(`${seed}:${roundId}:${microgame_id}:${expected}`),
  };
}

function buildChoiceLabels(answer: number, expected: number, digest: string): string[] {
  const gap = 1 + (hexSlice(digest, 8, 2) % 2);
  const labels = Array.from({ length: 4 }, (_, index) => String(answer + (index - expected) * gap));
  // Ensure uniqueness if answer-offset collides at zero gap edge cases.
  const unique = new Set(labels);
  if (unique.size !== 4) {
    return Array.from({ length: 4 }, (_, index) => String(answer + index - expected));
  }
  return labels;
}

export function validateRankedRound(
  seed: string,
  round: {
    round_id: number;
    microgame_id: string;
    challenge_digest: string;
    outcome: string;
    active_elapsed_ms: number;
    inputs: { x: number; y: number; at_ms: number }[];
    pause_intervals: { start_ms: number; end_ms: number }[];
  },
  games?: readonly string[], durationLimit?: number, exactDuration?: number,
): { ok: boolean; success: boolean; suspicious: boolean; duration_ms: number } {
  const challenge = rankedChallenge(seed, round.round_id, games, durationLimit, exactDuration);
  const base = contractFor(challenge.microgame_id);
  const contract = base && {...base,duration_ms:challenge.duration_ms};
  if (!contract || round.microgame_id !== challenge.microgame_id
    || round.challenge_digest !== challenge.challenge_digest
    || !Array.isArray(round.inputs) || round.inputs.length > 1
    || !Array.isArray(round.pause_intervals) || round.pause_intervals.length > 16) {
    return { ok: false, success: false, suspicious: false, duration_ms: 0 };
  }
  if (!Number.isSafeInteger(round.active_elapsed_ms) || round.active_elapsed_ms < 0
    || round.active_elapsed_ms > contract.duration_ms) {
    return { ok: false, success: false, suspicious: false, duration_ms: contract.duration_ms };
  }

  let previousPauseEnd = 0;
  let paused = 0;
  for (const pause of round.pause_intervals) {
    if (!pause || !Number.isSafeInteger(pause.start_ms) || !Number.isSafeInteger(pause.end_ms)
      || pause.start_ms < previousPauseEnd || pause.end_ms <= pause.start_ms
      || pause.start_ms > round.active_elapsed_ms + paused || pause.end_ms > 3_600_000) {
      return { ok: false, success: false, suspicious: false, duration_ms: contract.duration_ms };
    }
    previousPauseEnd = pause.end_ms;
    paused += pause.end_ms - pause.start_ms;
  }

  let success = false;
  let suspicious = false;
  const input = round.inputs[0];

  if (challenge.input_kind === 'none') {
    if (round.inputs.length !== 0) {
      success = false;
      if (round.active_elapsed_ms !== contract.duration_ms && round.outcome === 'failed') {
        /* tapped early */
      } else if (round.active_elapsed_ms !== contract.duration_ms) {
        return { ok: false, success: false, suspicious: false, duration_ms: contract.duration_ms };
      }
    } else if (round.active_elapsed_ms !== contract.duration_ms) {
      return { ok: false, success: false, suspicious: false, duration_ms: contract.duration_ms };
    } else {
      success = true;
    }
  } else if (challenge.input_kind === 'tap') {
    if (!input) {
      if (round.active_elapsed_ms !== contract.duration_ms) {
        return { ok: false, success: false, suspicious: false, duration_ms: contract.duration_ms };
      }
      success = false;
    } else {
      if (!bounded(input.x, 0, 1000) || !bounded(input.y, 0, 1000)
        || !bounded(input.at_ms, 0, contract.duration_ms - 1)
        || input.at_ms !== round.active_elapsed_ms) {
        return { ok: false, success: false, suspicious: false, duration_ms: contract.duration_ms };
      }
      const dx = input.x - (challenge.x ?? 0);
      const dy = input.y - (challenge.y ?? 0);
      const radius = challenge.radius ?? 120;
      success = dx * dx + dy * dy <= radius * radius;
      if (input.at_ms < contract.min_human_reaction_ms) suspicious = true;
    }
  } else {
    // choice / swipe: encode answer in x (0-3), y must be 0
    if (!input) {
      if (round.active_elapsed_ms !== contract.duration_ms) {
        return { ok: false, success: false, suspicious: false, duration_ms: contract.duration_ms };
      }
      success = false;
    } else {
      if (!bounded(input.x, 0, 3) || input.y !== 0
        || !bounded(input.at_ms, 0, contract.duration_ms - 1)
        || input.at_ms !== round.active_elapsed_ms) {
        return { ok: false, success: false, suspicious: false, duration_ms: contract.duration_ms };
      }
      success = input.x === challenge.expected;
      if (input.at_ms < contract.min_human_reaction_ms) suspicious = true;
    }
  }

  if (round.outcome !== (success ? 'success' : 'failed')) {
    return { ok: false, success: false, suspicious: false, duration_ms: contract.duration_ms };
  }
  return { ok: true, success, suspicious, duration_ms: contract.duration_ms };
}

function bounded(value: unknown, min: number, max: number): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value >= min && value <= max;
}

export function rankedRulesetPublic(catalog?: number) {
  return {
    ruleset_version: RANKED_CATALOG_VERSION,
    catalog_version: RANKED_CATALOG_VERSION,
    round_count: RANKED_ROUND_COUNT,
    session_duration_ms: RANKED_SESSION_DURATION_MS,
    abandon_penalty_rp: ABANDON_PENALTY_RP,
    network_grace_ms: NETWORK_GRACE_MS,
    games: catalogGames(catalog).map((id) => contractFor(id)!).map((game) => ({
      id: game.id,
      input_kind: game.input_kind,
      duration_ms: game.duration_ms,
      min_human_reaction_ms: game.min_human_reaction_ms,
      prompt_key: game.prompt_key,
    })),
  };
}

// -------------------------------------------------------------------------------------------------
// Match setup rules (Quick Match, AI Battle, friend Duels). Ranked never takes these.
// -------------------------------------------------------------------------------------------------

export const MATCH_DIFFICULTIES = ['easy', 'normal', 'hard', 'expert'] as const;
export type MatchDifficulty = (typeof MATCH_DIFFICULTIES)[number];
export const MATCH_DURATIONS_MS = [1000, 2000, 3000, 4000, 5000] as const;
export type MatchRules = { difficulty: MatchDifficulty; round_duration_ms: number; rounds: number; catalog?: number };
export const DEFAULT_MATCH_RULES: MatchRules = { difficulty: 'normal', round_duration_ms: 3000, rounds: RANKED_ROUND_COUNT };

/** Shortest round each game is solvable in; mirrors RankedCatalog.COMPATIBILITY in Godot. */
export const MIN_ROUND_DURATION_MS: Record<string, number> = {
  tap_target: 1000, dont_tap: 1000, swipe_direction: 2000, color_choice: 2000, odd_shape: 2000,
  largest_shape: 2000, smallest_shape: 2000, color_conflict: 2000, missing_number: 3000, quick_math: 3000,
  ...Object.fromEntries(FULL_ROWS.map(([id, shortest]) => [id, shortest])),
};
const HARD_MIN_ROUND_DURATION_MS: Record<string, number> = Object.fromEntries(FULL_ROWS.map(([id, , hard]) => [id, hard]));

/** Original catalog only; the full catalog plays every game at every difficulty and the client raises its level.
 * Every pool keeps tap_target and dont_tap, so a 1 s round always has a playable game. */
export const MATCH_GAME_POOLS: Record<MatchDifficulty, readonly string[]> = {
  easy: ['tap_target', 'dont_tap', 'swipe_direction', 'color_choice', 'largest_shape', 'smallest_shape'],
  normal: RANKED_GAME_IDS,
  hard: ['tap_target', 'dont_tap', 'swipe_direction', 'odd_shape', 'color_conflict', 'missing_number', 'quick_math'],
  expert: ['tap_target', 'dont_tap', 'odd_shape', 'color_conflict', 'missing_number', 'quick_math'],
};

/** Server-validated rules. Missing input means the client predates match setup: null keeps legacy behaviour. */
export function parseMatchRules(raw: unknown): MatchRules | null {
  if (raw === undefined || raw === null) return null;
  const value = raw as Record<string, unknown>;
  if (typeof raw !== 'object' || Array.isArray(raw)
    || !(MATCH_DIFFICULTIES as readonly unknown[]).includes(value.difficulty)
    || !(MATCH_DURATIONS_MS as readonly unknown[]).includes(value.round_duration_ms)
    || (value.rounds !== undefined && value.rounds !== RANKED_ROUND_COUNT)) {
    throw new MatchRulesError();
  }
  return { difficulty: value.difficulty as MatchDifficulty, round_duration_ms: value.round_duration_ms as number, rounds: RANKED_ROUND_COUNT };
}
export class MatchRulesError extends Error {}

export function matchRulesKey(rules: MatchRules | null): string | null {
  return rules ? `${rules.difficulty}:${rules.round_duration_ms}` : null;
}

/** Games a match draws from: the difficulty pool, playable inside the round, narrowed by any policy categories. */
export function matchGames(rules: MatchRules, allowed?: readonly string[]): string[] {
  const full = rules.catalog === FULL_CATALOG_VERSION;
  const hard = full && (rules.difficulty === 'hard' || rules.difficulty === 'expert');
  const pool = (full ? FULL_GAME_IDS : MATCH_GAME_POOLS[rules.difficulty]).filter(id =>
    ((hard ? HARD_MIN_ROUND_DURATION_MS[id] : undefined) ?? MIN_ROUND_DURATION_MS[id] ?? Infinity) <= rules.round_duration_ms);
  const narrowed = allowed ? pool.filter(id => allowed.includes(id)) : pool;
  return narrowed.length ? narrowed : pool;
}

export function matchRound(seed: string, roundId: number, rules: MatchRules, allowed?: readonly string[]): RoundChallenge {
  return rankedChallenge(seed, roundId, matchGames(rules, allowed), undefined, rules.round_duration_ms);
}

export function rulesFromColumns(difficulty: string | null, roundDurationMs: number | null, catalog?: number | null): MatchRules | null {
  if (!difficulty || !roundDurationMs) return null;
  return { difficulty: difficulty as MatchDifficulty, round_duration_ms: roundDurationMs, rounds: RANKED_ROUND_COUNT,
    ...(catalog === FULL_CATALOG_VERSION ? { catalog } : {}) };
}
