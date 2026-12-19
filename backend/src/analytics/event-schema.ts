import { MINIGAME_IDS } from '../admin/live-config';
import { ApiError } from '../common/http';

export const DAY = 86_400_000;
export const RETENTION_DAYS = 120;
export const MODES = ['classic','survival','extreme','zen','focus','marathon','practice','ranked','daily','weekly','duel','managed','ai_battle','quick_match'] as const;
export const PLATFORMS = ['android','ios','desktop'] as const;
export const LOCALES = ['en','tr'] as const;
export const VERSION = /^\d{1,3}\.\d{1,3}\.\d{1,3}$/;
/** OS-46: which rotation rule the client had to give up for a selection. */
export const RELAXED = ['none','small_pool','family','mechanic'] as const;
const ROTATION = ['fingerprint','relaxed','rejected'];
const uuid = /^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i;
const events: Record<string, readonly string[]> = {
  session_start:['session_id'], session_end:['session_id','duration_ms'], activity:[],
  onboarding:['stage'], game_start:['mode'], game_end:['mode','outcome'],
  minigame_selected:['session_id','mode','game','difficulty'], minigame_outcome:['mode','game','difficulty','outcome'],
  minigame_help:['game','stage'], matchmaking:['mode','stage'], challenge:['mode','stage'], season:['stage'],
  economy:['stage'], purchase:['stage'], ad_reward:['stage'], notification:['stage'],
};
const stages: Record<string, readonly string[]> = {
  onboarding:['started','tutorial_started','tutorial_completed','first_game_completed','completed'],
  minigame_help:['tutorial','hint'], matchmaking:['queued','matched','ai_fallback','cancelled','expired'],
  challenge:['viewed','started','completed'], season:['viewed','entered','completed'],
  economy:['wallet_viewed','earn_shown','spend_shown'], purchase:['offer_viewed','checkout_started','result_shown'],
  ad_reward:['offer_viewed','requested','result_shown'], notification:['opened','destination_viewed','action_completed'],
};
const invalid = (): never => { throw new ApiError(400,'ANALYTICS_INVALID','Invalid analytics event batch.'); };
const isObject = (value:unknown): value is Record<string,unknown> => Boolean(value) && typeof value==='object' && !Array.isArray(value);
function int(n:unknown,min:number,max:number): n is number {
  return typeof n==='number' && Number.isInteger(n) && n>=min && n<=max;
}
function member(value:unknown, allowed:readonly string[]): string {
  if (typeof value !== 'string' || !allowed.includes(value)) return invalid();
  return value;
}
function match(value:unknown, pattern:RegExp): string {
  if (typeof value !== 'string' || !pattern.test(value)) return invalid();
  return value;
}
export function utcDate(value:unknown): Date {
  const raw = match(value,/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{3})?Z$/);
  const date = new Date(raw);
  if (!Number.isFinite(date.valueOf()) || date.toISOString().slice(0,19)!==raw.slice(0,19)) return invalid();
  return date;
}
export function validateBatch(value:unknown, now = new Date()) {
  if (!isObject(value) || Object.keys(value).length!==2 || value.version!==1 ||
      !Array.isArray(value.events) || !int(value.events.length,1,50)) return invalid();
  return value.events.map((entry:unknown) => {
    if (!isObject(entry)) return invalid();
    const type = member(entry.type,Object.keys(events));
    const required = events[type]!;
    if (!required.every(key=>Object.hasOwn(entry,key))) return invalid();
    const common = ['id','type','at','platform','locale','app_version',...required];
    const withReaction = type==='minigame_outcome' && entry.outcome==='success';
    // game_start may carry the minigames publication version the client applied to that run (OS-43 mini-game sync).
    const optional = (key:string) => withReaction && key==='reaction_ms' || type==='game_start' && key==='config_version'
      || type==='minigame_selected' && ROTATION.includes(key);
    if (Object.keys(entry).some(key=>!common.includes(key) && !optional(key))) return invalid();
    const occurredAt = utcDate(entry.at);
    if (occurredAt.valueOf()<now.valueOf()-30*DAY || occurredAt.valueOf()>now.valueOf()+5*60_000) return invalid();
    const maybeNumber = (n:unknown,min:number,max:number) => n===undefined ? undefined : int(n,min,max) ? n : invalid();
    return {
      id:match(entry.id,uuid).toLowerCase(), version:1, type, occurredAt,
      platform:member(entry.platform,PLATFORMS), locale:member(entry.locale,LOCALES),
      appVersion:match(entry.app_version,VERSION),
      sessionId:entry.session_id===undefined ? undefined : match(entry.session_id,uuid).toLowerCase(),
      mode:entry.mode===undefined ? undefined : member(entry.mode,MODES),
      game:entry.game===undefined ? undefined : member(entry.game,MINIGAME_IDS),
      difficulty:maybeNumber(entry.difficulty,1,10), reactionMs:maybeNumber(entry.reaction_ms,1,60000),
      durationMs:maybeNumber(entry.duration_ms,0,12*60*60_000),
      configVersion:maybeNumber(entry.config_version,0,2147483647),
      fingerprint:maybeNumber(entry.fingerprint,0,2147483647), rejected:maybeNumber(entry.rejected,0,99),
      relaxed:entry.relaxed===undefined ? undefined : member(entry.relaxed,RELAXED),
      outcome:entry.outcome===undefined ? undefined : member(entry.outcome,type==='game_end'
        ? ['completed','failed','abandoned'] : ['success','failed','timeout','abandoned']),
      stage:entry.stage===undefined ? undefined : member(entry.stage,stages[type] ?? []),
    };
  });
}
