import { ApiError } from '../common/http';
import { isVersion } from '../admin/live-config';
import { RANKED_GAME_IDS } from '../competitive-runs/catalog';

export const CHALLENGE_KINDS = ['DAILY','WEEKLY','SPECIAL_EVENT','SEASON_MISSION'] as const;
export const CHALLENGE_TEMPLATES = {
  CATALOG_SPRINT: {games:[...RANKED_GAME_IDS], rounds:10, duration_ms:3000, min_correct:5},
  REACTION_TRIAL: {games:['tap_target','dont_tap','swipe_direction'], rounds:6, duration_ms:2000, min_correct:4},
} as const;
export interface ManagedRules {
  template: keyof typeof CHALLENGE_TEMPLATES;
  games: string[];
  difficulty: 'STANDARD' | 'EXPERT';
  rounds: number;
  duration_ms: number;
  min_correct: number;
  attempt_limit: number;
  participant_limit: number;
  min_ranked_matches: number;
  min_client_version: string;
  sc: number;
  cosmetics: string[];
  season_id?: string;
}
const uuid = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const utc = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{3})?Z$/;
export const invalid = (message: string): never => { throw new ApiError(400,'INVALID_CHALLENGE_DEFINITION',message); };
function int(value: unknown, min: number, max: number, label: string): number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value >= min && value <= max
    ? value : invalid(`Invalid ${label}.`);
}
export function challengeDate(value: unknown) {
  if (typeof value !== 'string' || !utc.test(value)) return invalid('Use ISO-8601 UTC timestamps.');
  const date = new Date(value);
  if (!Number.isFinite(date.valueOf()) || date.toISOString().slice(0,19) !== value.slice(0,19)) return invalid('Invalid UTC timestamp.');
  return date;
}
export function managedDefinition(input: Record<string, unknown>) {
  const allowed = ['kind','title','starts_at','ends_at','rules'];
  if (Object.keys(input).some(key=>!allowed.includes(key))) return invalid('Unknown definition field.');
  const kind = input.kind as typeof CHALLENGE_KINDS[number];
  if (!CHALLENGE_KINDS.includes(kind)) return invalid('Unknown challenge kind.');
  const title = typeof input.title === 'string' ? input.title.trim() : '';
  if (!title || title.length > 100) return invalid('Invalid challenge title.');
  const startsAt = challengeDate(input.starts_at);
  const endsAt = challengeDate(input.ends_at);
  if (endsAt <= startsAt || endsAt.valueOf() - startsAt.valueOf() > 92 * 86_400_000) return invalid('Invalid challenge time window.');
  const raw = input.rules;
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return invalid('Rules are required.');
  const rule = raw as Record<string, unknown>;
  const template = rule.template as ManagedRules['template'];
  if (!Object.hasOwn(CHALLENGE_TEMPLATES, template)) return invalid('Unknown challenge template.');
  const defaults = CHALLENGE_TEMPLATES[template];
  if (Object.keys(rule).some(key=>!['template','games','difficulty','rounds','duration_ms','min_correct','attempt_limit',
    'participant_limit','min_ranked_matches','min_client_version','sc','cosmetics','season_id'].includes(key))) return invalid('Unknown rules field.');
  const games = rule.games ?? defaults.games;
  if (!Array.isArray(games) || !games.length || games.length > RANKED_GAME_IDS.length || new Set(games).size !== games.length
    || games.some(id=>typeof id !== 'string' || !RANKED_GAME_IDS.includes(id))) return invalid('Invalid official game selection.');
  const rounds = int(rule.rounds ?? defaults.rounds,3,20,'round count');
  const difficulty = rule.difficulty ?? 'STANDARD';
  if (difficulty !== 'STANDARD' && difficulty !== 'EXPERT') return invalid('Invalid difficulty preset.');
  const durationMax = difficulty === 'EXPERT' ? 2000 : 3000;
  const duration_ms = int(rule.duration_ms ?? Math.min(defaults.duration_ms,durationMax),1500,durationMax,'round time limit');
  const cosmetics = rule.cosmetics ?? [];
  if (!Array.isArray(cosmetics) || cosmetics.length > 5 || new Set(cosmetics).size !== cosmetics.length
    || cosmetics.some(id=>typeof id !== 'string' || !/^[a-z0-9_.-]{1,64}$/.test(id))) return invalid('Invalid cosmetic rewards.');
  const client = rule.min_client_version;
  if (typeof client !== 'string' || !isVersion(client)) return invalid('A compatible client version floor is required.');
  const season = rule.season_id;
  if ((kind === 'SEASON_MISSION' || season !== undefined) && (typeof season !== 'string' || !uuid.test(season))) return invalid('Invalid season ID.');
  const rules: ManagedRules = {
    template, games: [...games], difficulty, rounds, duration_ms, min_correct: int(rule.min_correct ?? Math.min(rounds, defaults.min_correct),1,rounds,'completion threshold'),
    attempt_limit:int(rule.attempt_limit ?? 1,1,5,'attempt limit'), participant_limit:int(rule.participant_limit ?? 10000,1,10000,'participant limit'),
    min_ranked_matches:int(rule.min_ranked_matches ?? 0,0,200,'eligibility floor'), min_client_version:client,
    sc:int(rule.sc ?? 0,0,1000,'SC reward'), cosmetics:[...cosmetics], ...(typeof season === 'string' ? {season_id:season} : {}),
  };
  return {kind,title,startsAt,endsAt,rules};
}
