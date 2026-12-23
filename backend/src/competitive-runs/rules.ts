import { createHash } from 'node:crypto';
import {
  RANKED_CATALOG_VERSION, RANKED_ROUND_COUNT, RANKED_SESSION_DURATION_MS,
  catalogGames, matchGames, rankedChallenge, validateRankedRound, type MatchRules,
} from './catalog';

export interface RunConfig {
  mode_id: string;
  season_id?: string;
  managed?: {version:number;games:string[];rounds:number;practice:boolean};
  /** Duel match setup; absent on duels created before it (legacy catalog rounds). */
  match?: MatchRules;
  /** 3 = full game catalog; absent = original ten. Stored when the run is issued, so grading never changes. */
  catalog?: number;
  duration_ms: number;
  category_id?: string;
  challenge_id?: string;
  ruleset_version: number;
  client_version: string;
  capability_partition: string;
  assistance_partition: string;
}

export const RULESET_VERSION = 1;
export const MAX_ROUNDS = 2048;
export const CHUNK_SIZE = 64;
export const DAILY_CATALOG_VERSION = RANKED_CATALOG_VERSION;
export const DAILY_SESSION_DURATION_MS = RANKED_SESSION_DURATION_MS;

export function sha256(value: string): string {
  return createHash('sha256').update(value, 'utf8').digest('hex');
}

/** Legacy tap-only daily id (historical boards). */
export function dailyIdV1(now: Date, duration: number): string {
  return `ranked-daily:${now.toISOString().slice(0, 10)}:v1:${duration}:one_handed`;
}

/** OS-21 catalog v2 daily id — fixed session envelope, shared multi-game catalog. */
export function dailyId(now: Date, duration: number = DAILY_SESSION_DURATION_MS): string {
  return `ranked-daily:${now.toISOString().slice(0, 10)}:v2:${duration}:one_handed`;
}

export function dailySeed(id: string): string {
  return sha256(id).slice(0, 32);
}

export function utcDateString(now: Date = new Date()): string {
  return now.toISOString().slice(0, 10);
}

export function previousUtcDate(utcDate: string): string {
  const date = new Date(`${utcDate}T00:00:00Z`);
  date.setUTCDate(date.getUTCDate() - 1);
  return date.toISOString().slice(0, 10);
}

export function isDailyPractice(config: RunConfig): boolean {
  return config.mode_id === 'daily' && config.category_id === 'practice';
}

export function supports(config: RunConfig): boolean {
  const { mode_id, duration_ms, category_id, challenge_id } = config;
  if (!/^1\.0(?:\.\d+)?$/.test(config.client_version)
    || config.capability_partition !== 'one_handed' || config.assistance_partition !== 'standard'
    || ![1000, 2000, 3000, 4000, 5000].includes(duration_ms)) return false;
  switch (mode_id) {
    case 'ranked':
      return config.ruleset_version === RANKED_CATALOG_VERSION
        && duration_ms === RANKED_SESSION_DURATION_MS && !challenge_id && !category_id;
    case 'classic':
    case 'survival':
      return config.ruleset_version === 1 && !challenge_id && !category_id;
    case 'extreme':
      return config.ruleset_version === 1 && duration_ms === 1000 && !challenge_id && !category_id;
    case 'daily': {
      if (category_id && category_id !== 'practice') return false;
      const v2 = typeof challenge_id === 'string'
        && /^ranked-daily:\d{4}-\d\d-\d\d:v2:3000:one_handed$/.test(challenge_id)
        && config.ruleset_version === DAILY_CATALOG_VERSION
        && duration_ms === DAILY_SESSION_DURATION_MS
        && challenge_id.split(':')[3] === String(duration_ms);
      const v1 = typeof challenge_id === 'string'
        && /^ranked-daily:\d{4}-\d\d-\d\d:v1:\d{4}:one_handed$/.test(challenge_id)
        && config.ruleset_version === 1
        && challenge_id.split(':')[3] === String(duration_ms)
        && !category_id;
      return v2 || v1;
    }
    case 'duel':
      return config.ruleset_version === RANKED_CATALOG_VERSION
        && duration_ms === RANKED_SESSION_DURATION_MS
        && !category_id
        && typeof challenge_id === 'string' && /^[a-f0-9-]{36}$/i.test(challenge_id);
    default:
      return false;
  }
}

export function isCatalogMode(config: RunConfig): boolean {
  return config.mode_id === 'managed' || config.mode_id === 'ranked'
    || (config.mode_id === 'daily' && config.ruleset_version === DAILY_CATALOG_VERSION)
    || (config.mode_id === 'duel' && config.ruleset_version === RANKED_CATALOG_VERSION);
}

export function partition(config: RunConfig): string {
  const policy = isCatalogMode(config) ? `c${RANKED_CATALOG_VERSION}` : 'p1';
  return [config.mode_id, config.duration_ms, config.category_id ?? '', config.challenge_id ?? '',
    config.ruleset_version, policy,
    config.capability_partition, config.assistance_partition].join('|');
}

/** Legacy v1 tap-target manifest (classic / survival / extreme / duel / legacy daily). */
export function roundManifest(seed: string, roundId: number) {
  const digest = sha256(`${seed}:${roundId}`);
  const x = 200 + Number.parseInt(digest.slice(0, 4), 16) % 601;
  const y = 200 + Number.parseInt(digest.slice(4, 8), 16) % 601;
  const radius = 120;
  return { round_id: roundId, microgame_id: 'tap_target', x, y, radius,
    challenge_digest: sha256(`${seed}:${roundId}:${x}:${y}:${radius}`) };
}

export interface Evidence {
  round_id: number;
  microgame_id: string;
  challenge_digest: string;
  outcome: string;
  active_elapsed_ms: number;
  inputs: { x: number; y: number; at_ms: number }[];
  pause_intervals: { start_ms: number; end_ms: number }[];
}
export interface Submission {
  ticket: string;
  ruleset_version: number;
  final_score: number;
  rounds: Evidence[];
  session_duration_ms: number;
  completion_reason: string;
  idempotency_key: string;
}

const boundedInteger = (value: unknown, min: number, max: number): value is number =>
  typeof value === 'number' && Number.isSafeInteger(value) && value >= min && value <= max;

export function replay(config: RunConfig, seed: string, rounds: Evidence[], submission: Submission) {
  if (!Array.isArray(rounds) || rounds.length === 0 || rounds.length > MAX_ROUNDS) return null;
  if (isCatalogMode(config)) {
    return replayCatalog(seed, rounds, submission, config.managed, config.mode_id === 'managed' ? config.duration_ms : undefined,
      config.mode_id === 'duel' ? config.match : undefined, config.catalog);
  }
  const fixedLength = ['daily', 'duel'].includes(config.mode_id);
  const failureLimit = config.mode_id === 'survival' ? 3 : 1;
  let score = 0;
  let failures = 0;
  let active = 0;
  let totalPaused = 0;
  for (const [index, round] of rounds.entries()) {
    const target = roundManifest(seed, index + 1);
    if (!round || round.round_id !== target.round_id || round.microgame_id !== target.microgame_id
      || round.challenge_digest !== target.challenge_digest
      || !Array.isArray(round.inputs) || round.inputs.length > 1
      || !Array.isArray(round.pause_intervals) || round.pause_intervals.length > 16
      || !boundedInteger(round.active_elapsed_ms, 0, config.duration_ms)
      || (!fixedLength && failures >= failureLimit)) return null;
    let previousPauseEnd = 0;
    let paused = 0;
    for (const pause of round.pause_intervals) {
      if (!pause || !boundedInteger(pause.start_ms, previousPauseEnd, round.active_elapsed_ms + paused)
        || !boundedInteger(pause.end_ms, pause.start_ms + 1, 3_600_000)) return null;
      previousPauseEnd = pause.end_ms;
      paused += pause.end_ms - pause.start_ms;
    }
    const hasInput = round.inputs.length !== 0;
    const input = round.inputs[0];
    let succeeded = false;
    if (hasInput) {
      if (!input || !boundedInteger(input.x, 0, 1000) || !boundedInteger(input.y, 0, 1000)
        || !boundedInteger(input.at_ms, 0, config.duration_ms - 1)
        || input.at_ms !== round.active_elapsed_ms) return null;
      succeeded = (input.x - target.x) ** 2 + (input.y - target.y) ** 2 <= target.radius ** 2;
    } else if (round.active_elapsed_ms !== config.duration_ms) return null;
    if (round.outcome !== (succeeded ? 'success' : 'failed')) return null;
    if (succeeded) score++;
    else failures++;
    active += round.active_elapsed_ms;
    totalPaused += paused;
  }
  if (!boundedInteger(submission.session_duration_ms, active + totalPaused, 3_600_000)
    || score !== submission.final_score) return null;
  if (fixedLength) {
    if (rounds.length !== 10 || submission.completion_reason !== 'completed') return null;
  } else if (failures !== failureLimit || submission.completion_reason !== 'failed') return null;
  return { score, active, suspicious: false };
}

function replayCatalog(seed: string, rounds: Evidence[], submission: Submission, managed?: RunConfig["managed"], duration?: number,
  match?: MatchRules, catalog?: number) {
  if (rounds.length !== (managed?.rounds ?? RANKED_ROUND_COUNT) || submission.completion_reason !== 'completed'
    || submission.ruleset_version !== RANKED_CATALOG_VERSION) return null;
  let score = 0;
  let active = 0;
  let suspiciousRounds = 0;
  for (const [index, round] of rounds.entries()) {
    if (!round || round.round_id !== index + 1) return null;
    const checked = match
      ? validateRankedRound(seed, round, matchGames(match), undefined, match.round_duration_ms)
      : validateRankedRound(seed, round, managed?.games ?? catalogGames(catalog), duration);
    if (!checked.ok) return null;
    if (checked.success) score += 1;
    if (checked.suspicious) suspiciousRounds += 1;
    active += round.active_elapsed_ms;
    for (const pause of round.pause_intervals) active += pause.end_ms - pause.start_ms;
  }
  if (!boundedInteger(submission.session_duration_ms, active, 3_600_000)
    || score !== submission.final_score) return null;
  return { score, active, suspicious: suspiciousRounds >= (managed ? Math.ceil(managed.rounds * 0.8) : 8) };
}

export function matchStatsFromRounds(rounds: Evidence[]) {
  let correct = 0;
  let incorrect = 0;
  let timeouts = 0;
  let reactionSum = 0;
  let reactionSamples = 0;
  for (const round of rounds) {
    if (round.outcome === 'success') {
      correct += 1;
      if (round.inputs[0]) {
        reactionSum += round.inputs[0].at_ms;
        reactionSamples += 1;
      }
    } else if (round.inputs.length === 0) timeouts += 1;
    else incorrect += 1;
  }
  return {
    correct, incorrect, timeouts,
    average_reaction_ms: reactionSamples > 0 ? Math.round(reactionSum / reactionSamples) : null,
    reaction_sum_ms: reactionSum,
    reaction_samples: reactionSamples,
    accuracy: rounds.length > 0 ? correct / rounds.length : 0,
  };
}

export { rankedChallenge, RANKED_CATALOG_VERSION, RANKED_SESSION_DURATION_MS };
