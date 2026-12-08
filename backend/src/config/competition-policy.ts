import { AI_DIFFICULTIES, isDifficulty, type AiDifficulty } from '../matchmaking/ai-bots';
import { BOT_SKILL_QUOTA } from '../bots/bot-names';

export const GAME_CATEGORIES = {
  reaction: ['tap_target','dont_tap'], color: ['color_choice','color_conflict'],
  shape: ['odd_shape','largest_shape','smallest_shape'], logic: ['missing_number','quick_math'],
  direction: ['swipe_direction'],
} as const;

export interface AiPolicy {
  version: number;
  min_client_version?: string;
  timeout_seconds?: number;
  fallback_seconds?: number;
  rounds?: number;
  default_difficulty?: AiDifficulty;
  presets?: Partial<Record<AiDifficulty, {reaction_ms: [number,number]; accuracy: [number,number]}>>;
  categories?: (keyof typeof GAME_CATEGORIES)[];
}
export interface BotPolicy {
  version: number;
  target?: number;
  leaderboard_target?: number;
  score_interval_minutes?: number;
  distribution?: Record<string,number>;
}

const object = (v: unknown): v is Record<string, unknown> => !!v && typeof v === 'object' && !Array.isArray(v);
const integer = (v: unknown, min: number, max: number) => typeof v === 'number' && Number.isInteger(v) && v >= min && v <= max;
const range = (v: unknown, min: number, max: number, integers: boolean) => Array.isArray(v) && v.length === 2
  && v.every(n => typeof n === 'number' && n >= min && n <= max && (!integers || Number.isInteger(n))) && v[0] <= v[1];

export function validateCompetitionPolicy(domain: 'bots' | 'ai', value: Record<string, unknown>): string[] {
  const numbers: Record<string, [number,number]> = domain === 'bots'
    ? {target: [0,500], leaderboard_target: [0,500], score_interval_minutes: [1,1440]}
    : {timeout_seconds: [5,120], fallback_seconds: [5,120], rounds: [3,10]};
  const booleans = domain === 'bots' ? ['enabled','leaderboards','dynamic_scores','auto_reduction']
    : ['quick_match','ai_battle','adaptive_difficulty','fallback'];
  const fields = domain === 'bots' ? ['distribution'] : ['default_difficulty','presets','categories'];
  const errors: string[] = [];
  for (const [key, entry] of Object.entries(value)) {
    if (Object.hasOwn(numbers,key)) {
      if (!integer(entry,...numbers[key]!)) errors.push(`INVALID_RANGE:${key}`);
    } else if (booleans.includes(key)) {
      if (typeof entry !== 'boolean') errors.push(`INVALID_BOOLEAN:${key}`);
    } else if (!fields.includes(key)) errors.push(`UNKNOWN_FIELD:${key}`);
  }
  if (domain === 'bots' && value.distribution !== undefined) {
    const distribution = value.distribution;
    if (!object(distribution) || Object.keys(distribution).length !== Object.keys(BOT_SKILL_QUOTA).length
      || Object.keys(BOT_SKILL_QUOTA).some(key => !integer(distribution[key], 0, 100))
      || Object.values(distribution).reduce<number>((sum,n)=>sum+Number(n),0) !== 100) errors.push('INVALID_BOT_DISTRIBUTION');
  }
  if (domain === 'ai') {
    if (value.default_difficulty !== undefined && !isDifficulty(value.default_difficulty)) errors.push('INVALID_AI_DIFFICULTY');
    if (value.categories !== undefined && (!Array.isArray(value.categories) || value.categories.length < 1
      || value.categories.length > Object.keys(GAME_CATEGORIES).length
      || new Set(value.categories).size !== value.categories.length
      || value.categories.some(k => typeof k !== 'string' || !Object.hasOwn(GAME_CATEGORIES,k)))) errors.push('INVALID_AI_CATEGORIES');
    if (value.presets !== undefined && (!object(value.presets) || Object.entries(value.presets).some(([key,preset]) =>
      !AI_DIFFICULTIES.includes(key as AiDifficulty) || !object(preset) || Object.keys(preset).length !== 2
      || !range(preset.reaction_ms,130,2500,true) || !range(preset.accuracy,0.1,0.99,false)))) errors.push('INVALID_AI_PRESET');
    if ((value.timeout_seconds !== undefined || value.fallback_seconds !== undefined)
      && (!integer(value.timeout_seconds,5,120) || !integer(value.fallback_seconds,5,120)
        || Number(value.fallback_seconds) > Number(value.timeout_seconds))) errors.push('INVALID_MATCHMAKING_WINDOW');
  }
  return errors;
}
