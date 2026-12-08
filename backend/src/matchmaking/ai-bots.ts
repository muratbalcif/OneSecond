import { createHash } from 'node:crypto';
import { RANKED_CATALOG, contractFor, rankedRoundOrder } from '../competitive-runs/catalog';

/**
 * OS-37 AI opponents. The same tables and the same seeded algorithm live in
 * `core/ai_battle/ai_bots.gd`; `test/matchmaking.test.cjs` pins golden values so the two never drift.
 * A bot's whole match is decided from (seed, difficulty) before round 1 and never looks at the player.
 */
export const AI_DIFFICULTIES = ['easy', 'normal', 'hard', 'expert', 'legendary'] as const;
export type AiDifficulty = (typeof AI_DIFFICULTIES)[number];
export type PlayStyle = 'steady' | 'aggressive' | 'careful';

export interface BotProfile {
  difficulty: AiDifficulty;
  bot_id: string;
  name: string;
  color: string;
  reaction_ms: [number, number];
  accuracy: [number, number];
  style: PlayStyle;
  /** Per-minigame [accuracy multiplier, reaction multiplier]; missing games are [1, 1]. */
  skills: Record<string, [number, number]>;
}

export const BOT_PROFILES: Record<AiDifficulty, BotProfile> = {
  easy: {
    difficulty: 'easy', bot_id: 'pixel_bot', name: 'Pixel Bot', color: '#34D399',
    reaction_ms: [650, 1200], accuracy: [0.55, 0.70], style: 'steady',
    skills: { tap_target: [1.08, 0.95], swipe_direction: [1.05, 1], quick_math: [0.85, 1.1], missing_number: [0.88, 1.1], color_conflict: [0.9, 1.05] },
  },
  normal: {
    difficulty: 'normal', bot_id: 'nova_bot', name: 'Nova Bot', color: '#22D3EE',
    reaction_ms: [400, 850], accuracy: [0.70, 0.82], style: 'steady',
    skills: { color_choice: [1.04, 0.95], color_conflict: [0.94, 1.05], quick_math: [0.95, 1.08] },
  },
  hard: {
    difficulty: 'hard', bot_id: 'cyber_bot', name: 'Cyber Bot', color: '#C084FC',
    reaction_ms: [280, 600], accuracy: [0.82, 0.90], style: 'aggressive',
    skills: { tap_target: [1.04, 0.9], swipe_direction: [1.03, 0.9], dont_tap: [0.9, 1], odd_shape: [0.95, 1.05] },
  },
  expert: {
    difficulty: 'expert', bot_id: 'phantom_ai', name: 'Phantom AI', color: '#FCD34D',
    reaction_ms: [190, 420], accuracy: [0.90, 0.96], style: 'careful',
    skills: { missing_number: [1.03, 0.95], quick_math: [1.02, 0.95], swipe_direction: [0.97, 1.1] },
  },
  legendary: {
    difficulty: 'legendary', bot_id: 'omega_ai', name: 'Omega AI', color: '#F472B6',
    reaction_ms: [130, 320], accuracy: [0.95, 0.99], style: 'aggressive',
    skills: { quick_math: [0.97, 1.1], color_conflict: [0.98, 1.05] },
  },
};

export interface BotRound {
  round_id: number;
  microgame_id: string;
  success: boolean;
  timed_out: boolean;
  reaction_ms: number;
}

export interface BotResult {
  difficulty: AiDifficulty;
  score: number;
  correct: number;
  incorrect: number;
  timeouts: number;
  average_reaction_ms: number | null;
  rounds: BotRound[];
}

export function isDifficulty(value: unknown): value is AiDifficulty {
  return typeof value === 'string' && (AI_DIFFICULTIES as readonly string[]).includes(value);
}

/** Uniform [0, 1) from SHA-256; GDScript uses the identical string and first 8 hex digits. */
export function botUnit(seed: string, difficulty: string, round: number, k: number): number {
  const digest = createHash('sha256').update(`${seed}:bot:${difficulty}:${round}:${k}`, 'utf8').digest('hex');
  return Number.parseInt(digest.slice(0, 8), 16) / 4294967296;
}

function shape(style: PlayStyle, a: number, b: number): number {
  if (style === 'aggressive') return Math.min(a, b);
  if (style === 'careful') return Math.max(a, b);
  return (a + b) / 2;
}

/** Reaction is clamped above the catalog's human floor (never "suspicious") and below the round limit. */
export function simulateBot(seed: string, difficulty: AiDifficulty, rounds = 10,
  overrides?: { reaction_ms: [number,number]; accuracy: [number,number] }, games?: readonly string[],
  roundDurationMs?: number): BotResult {
  const profile = {...BOT_PROFILES[difficulty], ...overrides};
  const accuracy = profile.accuracy[0] + botUnit(seed, difficulty, 0, 0) * (profile.accuracy[1] - profile.accuracy[0]);
  const order = games ? rankedRoundOrder(seed).filter(id => games.includes(id)) : rankedRoundOrder(seed);
  const out: BotRound[] = [];
  let reactionSum = 0;
  let reactionCount = 0;
  for (let round = 1; round <= rounds; round += 1) {
    const microgame_id = order[(round - 1) % order.length]!;
    const base = contractFor(microgame_id)!;
    const contract = roundDurationMs ? {...base,duration_ms:roundDurationMs} : base;
    const [accMul, speedMul] = profile.skills[microgame_id] ?? [1, 1];
    const t = shape(profile.style, botUnit(seed, difficulty, round, 1), botUnit(seed, difficulty, round, 2));
    const raw = (profile.reaction_ms[0] + t * (profile.reaction_ms[1] - profile.reaction_ms[0])) * speedMul;
    const reaction = Math.round(Math.min(contract.duration_ms - 50, Math.max(contract.min_human_reaction_ms + 20, raw)));
    const success = botUnit(seed, difficulty, round, 3) < Math.min(0.995, accuracy * accMul);
    const noInput = contract.input_kind === 'none';
    out.push({ round_id: round, microgame_id, success, timed_out: false, reaction_ms: noInput ? contract.duration_ms : reaction });
    if (success && !noInput) {
      reactionSum += reaction;
      reactionCount += 1;
    }
  }
  const correct = out.filter((row) => row.success).length;
  return {
    difficulty, score: correct, correct, incorrect: out.length - correct, timeouts: 0,
    average_reaction_ms: reactionCount ? Math.round(reactionSum / reactionCount) : null, rounds: out,
  };
}

/** Every profile must be playable inside every catalog game's limit with a non-suspicious reaction. */
export function validateProfiles(): string[] {
  const problems: string[] = [];
  for (const profile of Object.values(BOT_PROFILES)) {
    for (const game of RANKED_CATALOG) {
      const speed = profile.skills[game.id]?.[1] ?? 1;
      if (profile.reaction_ms[1] * speed >= game.duration_ms - 50) problems.push(`${profile.bot_id}:${game.id}:too_slow`);
      const acc = profile.accuracy[1] * (profile.skills[game.id]?.[0] ?? 1);
      if (acc > 1.0) problems.push(`${profile.bot_id}:${game.id}:accuracy`);
    }
    if (profile.reaction_ms[0] >= profile.reaction_ms[1] || profile.accuracy[0] >= profile.accuracy[1]) {
      problems.push(`${profile.bot_id}:range`);
    }
  }
  return problems;
}

export interface AdaptiveInput {
  level?: number;
  average_reaction_ms?: number | null;
  success_rate?: number | null;
  recent_results?: string[];
  rating_points?: number | null;
}

/** Difficulty from player level, reaction, success rate, ranked skill, then nudged by the last 3 results. */
export function adaptiveDifficulty(input: AdaptiveInput): AiDifficulty {
  const parts: number[] = [];
  if (typeof input.level === 'number' && input.level > 0) parts.push(Math.min(4, input.level / 8));
  if (typeof input.average_reaction_ms === 'number' && input.average_reaction_ms > 0) {
    parts.push(Math.max(0, Math.min(4, (1000 - input.average_reaction_ms) / 175)));
  }
  if (typeof input.success_rate === 'number') parts.push(Math.max(0, Math.min(4, (input.success_rate - 0.5) * 8)));
  if (typeof input.rating_points === 'number' && input.rating_points > 0) parts.push(Math.min(4, input.rating_points / 500));
  let index = parts.length ? Math.round(parts.reduce((a, b) => a + b, 0) / parts.length) : 1;
  const recent = (input.recent_results ?? []).slice(-3);
  if (recent.length === 3 && recent.every((r) => r === 'WIN')) index += 1;
  if (recent.length === 3 && recent.every((r) => r === 'LOSS')) index -= 1;
  return AI_DIFFICULTIES[Math.max(0, Math.min(4, index))]!;
}

/** Capped, outcome-based XP. Same table in Godot. */
export const AI_XP = { WIN: 30, DRAW: 20, LOSS: 10, dailyCap: 150 } as const;
