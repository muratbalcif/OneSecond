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

export function contractFor(id: string): GameContract | undefined {
  return RANKED_CATALOG.find((game) => game.id === id);
}

function hexSlice(digest: string, start: number, length: number): number {
  return Number.parseInt(digest.slice(start, start + length), 16);
}

/** Deterministic round order: all 10 catalog games, shuffled by seed. */
export function rankedRoundOrder(seed: string): string[] {
  const items = RANKED_CATALOG.map((game, index) => ({
    id: game.id,
    key: catalogSha256(`${seed}:order:${index}`),
  }));
  items.sort((a, b) => (a.key < b.key ? -1 : a.key > b.key ? 1 : a.id.localeCompare(b.id)));
  return items.map((item) => item.id);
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

export function rankedChallenge(seed: string, roundId: number, games?: readonly string[], durationLimit?: number): RoundChallenge {
  const order = games ? rankedRoundOrder(seed).filter(id => games.includes(id)) : rankedRoundOrder(seed);
  const microgame_id = order[(roundId - 1) % order.length]!;
  const base = contractFor(microgame_id)!;
  const contract = durationLimit ? {...base,duration_ms:Math.min(base.duration_ms,durationLimit)} : base;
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
  games?: readonly string[], durationLimit?: number,
): { ok: boolean; success: boolean; suspicious: boolean; duration_ms: number } {
  const challenge = rankedChallenge(seed, round.round_id, games, durationLimit);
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

export function rankedRulesetPublic() {
  return {
    ruleset_version: RANKED_CATALOG_VERSION,
    catalog_version: RANKED_CATALOG_VERSION,
    round_count: RANKED_ROUND_COUNT,
    session_duration_ms: RANKED_SESSION_DURATION_MS,
    abandon_penalty_rp: ABANDON_PENALTY_RP,
    network_grace_ms: NETWORK_GRACE_MS,
    games: RANKED_CATALOG.map((game) => ({
      id: game.id,
      input_kind: game.input_kind,
      duration_ms: game.duration_ms,
      min_human_reaction_ms: game.min_human_reaction_ms,
      prompt_key: game.prompt_key,
    })),
  };
}
