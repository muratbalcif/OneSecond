import { createHash } from 'node:crypto';
import { RANKED_DURATION_MS, RANKED_ROUND_COUNT } from '../ranked/leagues';

export interface RunConfig {
  mode_id: string;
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

export function sha256(value: string): string {
  return createHash('sha256').update(value, 'utf8').digest('hex');
}

export function dailyId(now: Date, duration: number): string {
  return `ranked-daily:${now.toISOString().slice(0, 10)}:v1:${duration}:one_handed`;
}

export function dailySeed(id: string): string {
  return sha256(id).slice(0, 32);
}

export function supports(config: RunConfig): boolean {
  const { mode_id, duration_ms, category_id, challenge_id } = config;
  if (config.ruleset_version !== 1 || !/^1\.0(?:\.\d+)?$/.test(config.client_version)
    || config.capability_partition !== 'one_handed' || config.assistance_partition !== 'standard'
    || ![1000, 2000, 3000, 4000, 5000].includes(duration_ms) || category_id) return false;
  switch (mode_id) {
    case 'ranked':
      return duration_ms === RANKED_DURATION_MS && !challenge_id;
    case 'classic':
    case 'survival':
      return !challenge_id;
    case 'extreme':
      return duration_ms === 1000 && !challenge_id;
    case 'daily':
      return typeof challenge_id === 'string' && /^ranked-daily:\d{4}-\d\d-\d\d:v1:\d{4}:one_handed$/.test(challenge_id)
        && challenge_id.split(':')[3] === String(duration_ms);
    case 'duel':
      return typeof challenge_id === 'string' && /^[a-f0-9-]{36}$/i.test(challenge_id);
    default:
      return false;
  }
}

export function partition(config: RunConfig): string {
  return [config.mode_id, config.duration_ms, config.category_id ?? '', config.challenge_id ?? '',
    config.ruleset_version, 'p1', config.capability_partition, config.assistance_partition].join('|');
}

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
  const fixedLength = ['daily', 'duel', 'ranked'].includes(config.mode_id);
  const expectedRounds = config.mode_id === 'ranked' ? RANKED_ROUND_COUNT : 10;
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
    if (rounds.length !== expectedRounds || submission.completion_reason !== 'completed') return null;
  } else if (failures !== failureLimit || submission.completion_reason !== 'failed') return null;
  return { score, active };
}
