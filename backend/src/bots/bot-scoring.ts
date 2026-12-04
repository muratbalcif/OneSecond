import type { BotSkill } from './bot-names';

/** Successful-round score bands derived from classic/survival tap-count scoring. */
const SKILL_BAND: Readonly<Record<BotSkill, { min: number; max: number; rpMin: number; rpMax: number }>> = {
  BEGINNER: { min: 6, max: 28, rpMin: 800, rpMax: 1050 },
  AMATEUR: { min: 18, max: 58, rpMin: 950, rpMax: 1250 },
  INTERMEDIATE: { min: 42, max: 115, rpMin: 1100, rpMax: 1450 },
  PROFESSIONAL: { min: 85, max: 220, rpMin: 1300, rpMax: 1750 },
  ELITE: { min: 160, max: 380, rpMin: 1600, rpMax: 2200 },
};

const DURATION_FACTOR: Readonly<Record<number, number>> = {
  1000: 0.55,
  2000: 0.8,
  3000: 1.0,
  4000: 1.12,
  5000: 1.22,
};

export function skillBand(skill: BotSkill) {
  return SKILL_BAND[skill];
}

export function durationFactor(durationMs: number): number {
  return DURATION_FACTOR[durationMs] ?? 1;
}

export function modeFactor(modeId: string): number {
  switch (modeId) {
    case 'survival': return 1.15;
    case 'extreme': return 0.7;
    case 'ranked': return 0.04; // catalog sessions cap near 10
    case 'daily': return 0.04;
    default: return 1;
  }
}

export function clampScore(value: number, modeId: string): number {
  const rounded = Math.max(0, Math.floor(value));
  if (modeId === 'ranked' || modeId === 'daily') return Math.min(10, rounded);
  return Math.min(500, rounded);
}

export function sampleScore(opts: {
  skill: BotSkill;
  modeId: string;
  durationMs: number;
  multiplier: number;
  rng: () => number;
}): number {
  const band = skillBand(opts.skill);
  const span = band.max - band.min;
  const raw = band.min + opts.rng() * span;
  const scaled = raw * durationFactor(opts.durationMs) * modeFactor(opts.modeId) * opts.multiplier;
  const jitter = 1 + (opts.rng() - 0.5) * 0.18;
  return clampScore(scaled * jitter, opts.modeId);
}

export function sampleRating(skill: BotSkill, multiplier: number, rng: () => number): number {
  const band = skillBand(skill);
  const raw = band.rpMin + rng() * (band.rpMax - band.rpMin);
  return Math.max(0, Math.floor(raw * multiplier));
}

/** Mulberry32 — deterministic per-seed RNG for reproducible bot rolls. */
export function rngFromSeed(seed: string): () => number {
  let h = 2166136261;
  for (let i = 0; i < seed.length; i += 1) {
    h ^= seed.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return () => {
    h += 0x6D2B79F5;
    let t = h;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function periodKeys(now = new Date()): {
  allTime: { kind: string; key: string };
  daily: { kind: string; key: string };
  weekly: { kind: string; key: string };
} {
  const dailyKey = now.toISOString().slice(0, 10);
  const midnight = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());
  const weekStart = new Date(midnight - ((now.getUTCDay() + 6) % 7) * 86_400_000);
  return {
    allTime: { kind: 'all_time', key: 'all' },
    daily: { kind: 'daily', key: dailyKey },
    weekly: { kind: 'weekly', key: weekStart.toISOString().slice(0, 10) },
  };
}

export function partitionsForModes(): Array<{ mode_id: string; duration_ms: number; partition: string }> {
  const out: Array<{ mode_id: string; duration_ms: number; partition: string }> = [];
  for (const mode of ['classic', 'survival'] as const) {
    for (const duration of [1000, 2000, 3000, 4000, 5000]) {
      out.push({
        mode_id: mode,
        duration_ms: duration,
        partition: `${mode}|${duration}||1|p1|one_handed|standard`,
      });
    }
  }
  out.push({
    mode_id: 'extreme',
    duration_ms: 1000,
    partition: 'extreme|1000||1|p1|one_handed|standard',
  });
  return out;
}
