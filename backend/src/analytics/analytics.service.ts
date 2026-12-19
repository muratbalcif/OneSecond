import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { createHash } from 'node:crypto';
import { MINIGAME_CATALOG } from '../admin/live-config';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { utc } from '../notifications/push.service';
import { DAY, RETENTION_DAYS, utcDate, validateBatch } from './event-schema';

export interface AnalyticsQuery {
  from?: string;
  to?: string;
  platform?: string;
  locale?: string;
  app_version?: string;
  mode?: string;
  difficulty?: number;
}

const metric = (value: unknown, source: string, status = value===null ? 'unavailable' : 'measured') => ({value,source,status});
const collected = 'Authenticated client event stream';
const unavailable = (source: string) => metric(null,source);
const countRate = (n: number, total: number) => total > 0 ? n/total : null;

const CASUAL = ['classic','survival','extreme','zen','focus','marathon','practice'];
/** Modes whose games the client's rotation picks. Practice repeats one chosen game; competitive pools are fixed. */
const ROTATED = CASUAL.filter(mode=>mode!=='practice');
const catalogRows = Prisma.join(Object.entries(MINIGAME_CATALOG).map(([id,row])=>Prisma.sql`(${id},${row.family},${row.mechanic})`));

@Injectable()
export class AnalyticsService {
  constructor(private readonly db: PrismaService, private readonly redis: RedisService) {}

  async ingest(playerId: string, body: unknown) {
    const events = validateBatch(body);
    const result = await this.db.analyticsEvent.createMany({data:events.map(event=>({...event,playerId})),skipDuplicates:true});
    return {version:1,accepted:result.count,duplicates:events.length-result.count};
  }

  async prune(now = new Date()) {
    const cutoff = new Date(now.valueOf()-RETENTION_DAYS*DAY);
    return this.db.$executeRaw`DELETE FROM "AnalyticsEvent" WHERE ("playerId",id) IN (
      SELECT "playerId",id FROM "AnalyticsEvent" WHERE "occurredAt"<${utc(cutoff)}
      ORDER BY "occurredAt","playerId",id LIMIT 5000 FOR UPDATE SKIP LOCKED)`;
  }

  async report(query: AnalyticsQuery, kind: 'overview'|'minigames', now = new Date()) {
    const to = query.to ? utcDate(query.to) : now;
    const from = query.from ? utcDate(query.from) : new Date(to.valueOf()-7*DAY);
    if (from >= to || to > now || from.valueOf()<now.valueOf()-RETENTION_DAYS*DAY || to.valueOf()-from.valueOf()>31*DAY) {
      throw new ApiError(400,'ANALYTICS_RANGE','Use a range of at most 31 days inside the retention window.');
    }
    const key = 'os:analytics:v2:' + createHash('sha256').update(JSON.stringify([
      kind, query.from ?? 'rolling-7d', query.to ?? 'now', query.platform, query.locale, query.app_version, query.mode, query.difficulty,
    ])).digest('hex');
    try {
      const cached = await this.redis.client.get(key);
      if (cached) return JSON.parse(cached) as unknown;
    } catch { /* PostgreSQL still serves the bounded query. */ }
    const where = Prisma.sql`
      AND p."deletingAt" IS NULL
      ${query.platform ? Prisma.sql`AND e.platform=${query.platform}` : Prisma.empty}
      ${query.locale ? Prisma.sql`AND e.locale=${query.locale}` : Prisma.empty}
      ${query.app_version ? Prisma.sql`AND e."appVersion"=${query.app_version}` : Prisma.empty}
      ${query.mode ? Prisma.sql`AND e.mode=${query.mode}` : Prisma.empty}
      ${query.difficulty===undefined ? Prisma.empty : Prisma.sql`AND e.difficulty=${query.difficulty}`}`;
    const data = await this.db.$transaction(async tx=>{
      await tx.$executeRaw`SET LOCAL statement_timeout = '7s'`;
      if (kind==='minigames') return this.minigames(tx,from,to,where);
      return this.overview(tx,from,to,where,query,now);
    },{timeout:30_000,isolationLevel:'RepeatableRead'});
    const result = {schema_version:1,range:{from:from.toISOString(),to:to.toISOString(),timezone:'UTC'},...data};
    await this.redis.client.set(key,JSON.stringify(result),{EX:60}).catch(()=>undefined);
    return result;
  }

  private async overview(tx: Prisma.TransactionClient, from: Date,to:Date,where:Prisma.Sql,query:AnalyticsQuery,now:Date) {
    const rows = await tx.$queryRaw<Array<{type:string;mode:string|null;stage:string|null;outcome:string|null;events:number;players:number}>>`
      SELECT type,mode,stage,outcome,count(*)::int events,count(DISTINCT e."playerId")::int players
      FROM "AnalyticsEvent" e JOIN "Player" p ON p.id=e."playerId"
      WHERE e."occurredAt">=${utc(from)} AND e."occurredAt"<${utc(to)} ${where}
      GROUP BY type,mode,stage,outcome ORDER BY type,mode,stage,outcome`;
    const gameplayFilter = query.mode!==undefined || query.difficulty!==undefined;
    const [activity] = await tx.$queryRaw<Array<{dau:number;wau:number;mau:number}>>`
      SELECT count(DISTINCT e."playerId") FILTER (WHERE e."occurredAt">=${utc(new Date(to.valueOf()-DAY))})::int dau,
        count(DISTINCT e."playerId") FILTER (WHERE e."occurredAt">=${utc(new Date(to.valueOf()-7*DAY))})::int wau,
        count(DISTINCT e."playerId")::int mau
      FROM "AnalyticsEvent" e JOIN "Player" p ON p.id=e."playerId"
      WHERE e."occurredAt">=${utc(new Date(to.valueOf()-30*DAY))} AND e."occurredAt"<${utc(to)} ${where}`;
    const [sessions] = gameplayFilter ? [] : await tx.$queryRaw<Array<{sessions:number;ended:number;average_ms:number|null}>>`
      WITH runs AS (
        SELECT e."playerId",e."sessionId",bool_or(e.type='session_start') started,
          max(e."durationMs") FILTER (WHERE e.type='session_end') duration
        FROM "AnalyticsEvent" e JOIN "Player" p ON p.id=e."playerId"
        WHERE e.type IN ('session_start','session_end') AND e."occurredAt">=${utc(from)} AND e."occurredAt"<${utc(to)} ${where}
        GROUP BY e."playerId",e."sessionId"
      ) SELECT count(*) FILTER (WHERE started)::int sessions,
        count(duration) FILTER (WHERE started)::int ended,
        avg(duration) FILTER (WHERE started)::float8 average_ms FROM runs`;
    const cohorts = gameplayFilter ? null : await this.cohorts(tx,from,to,where,now);
    const [onboarding] = gameplayFilter ? [] : await tx.$queryRaw<Array<Record<string,number>>>`
      WITH observations AS (
        SELECT e."playerId",
          min(e."occurredAt") FILTER (WHERE stage='started') started,
          min(e."occurredAt") FILTER (WHERE stage='tutorial_started') tutorial_started,
          min(e."occurredAt") FILTER (WHERE stage='tutorial_completed') tutorial_completed,
          min(e."occurredAt") FILTER (WHERE stage='first_game_completed') first_game_completed,
          min(e."occurredAt") FILTER (WHERE stage='completed') completed
        FROM "AnalyticsEvent" e JOIN "Player" p ON p.id=e."playerId"
        WHERE e.type='onboarding' AND e."occurredAt">=${utc(from)} AND e."occurredAt"<${utc(to)} ${where}
        GROUP BY e."playerId"
      )
      SELECT count(started)::int started,
        count(*) FILTER (WHERE tutorial_started>=started)::int tutorial_started,
        count(*) FILTER (WHERE tutorial_completed>=tutorial_started AND tutorial_started>=started)::int tutorial_completed,
        count(*) FILTER (WHERE first_game_completed>=tutorial_completed AND tutorial_completed>=tutorial_started AND tutorial_started>=started)::int first_game_completed,
        count(*) FILTER (WHERE completed>=first_game_completed AND first_game_completed>=tutorial_completed
          AND tutorial_completed>=tutorial_started AND tutorial_started>=started)::int completed
      FROM observations`;
    const checkout = rows.find(r=>r.type==='purchase'&&r.stage==='checkout_started');
    const opened = rows.find(r=>r.type==='notification'&&r.stage==='opened');
    const acted = rows.find(r=>r.type==='notification'&&r.stage==='action_completed');
    const activityObserved = rows.length>0 || Boolean(activity?.mau);
    return {
      client_reported: {
        activity:metric(activityObserved ? activity : null,collected,activityObserved?'estimated':'unavailable'),
        sessions:metric(activityObserved ? sessions ?? null : null,collected),
        onboarding:metric(onboarding?.started ? {...onboarding,conversion_rate:countRate(onboarding.completed!,onboarding.started)} : null,collected),
        game_modes:metric(activityObserved ? rows.filter(row=>row.type==='game_start'||row.type==='game_end') : null,collected),
        retention:metric(cohorts?.length ? cohorts : null,'First observed session within retained telemetry; exact UTC return day',cohorts?.length?'estimated':'unavailable'),
        notification_engagement:metric(opened||acted ? {opened_players:opened?.players ?? 0,action_players:acted?.players ?? 0} : null,collected),
        checkout_intent:metric(checkout?.players ?? null,collected),
        event_counts:metric(activityObserved ? rows : null,collected),
      },
      server_verified:await this.verified(tx,from,to,query),
    };
  }

  private cohorts(tx: Prisma.TransactionClient,from:Date,to:Date,where:Prisma.Sql,now:Date) {
    const cutoff = new Date(now.valueOf()-RETENTION_DAYS*DAY);
    return tx.$queryRaw<Array<{cohort:string;day:number;size:number;returned:number|null;rate:number|null}>>`
      WITH observations AS (
        SELECT DISTINCT e."playerId" player,e."occurredAt"::date AS active_day
        FROM "AnalyticsEvent" e JOIN "Player" p ON p.id=e."playerId"
        WHERE e."occurredAt">=${utc(cutoff)} AND e."occurredAt"<${utc(to)} ${where}
      ), first_session AS (
        SELECT e."playerId" player,min(e."occurredAt") initial
        FROM "AnalyticsEvent" e JOIN "Player" p ON p.id=e."playerId"
        WHERE e.type='session_start' AND e."occurredAt">=${utc(cutoff)} AND e."occurredAt"<${utc(to)} ${where}
        GROUP BY e."playerId"
      )
      SELECT f.initial::date::text cohort,d.horizon AS "day",count(*)::int size,
        CASE WHEN (f.initial::date+d.horizon+1)::timestamp<=${utc(to)} THEN count(o.player)::int END returned,
        CASE WHEN (f.initial::date+d.horizon+1)::timestamp<=${utc(to)} THEN count(o.player)::float8/count(*) END rate
      FROM first_session f CROSS JOIN (VALUES (1),(3),(7),(14),(30)) d(horizon)
      LEFT JOIN observations o ON o.player=f.player AND o.active_day=f.initial::date+d.horizon
      WHERE f.initial>=${utc(from)} GROUP BY f.initial::date,d.horizon ORDER BY f.initial::date,d.horizon`;
  }

  private async verified(tx: Prisma.TransactionClient,from:Date,to:Date,q:AnalyticsQuery) {
    const dimensions = Boolean(q.locale||q.app_version||q.mode||q.difficulty!==undefined);
    const purchaseScope = !dimensions;
    const globalScope = purchaseScope && !q.platform;
    const purchases = purchaseScope ? await tx.$queryRaw`
      SELECT platform,
        count(*) FILTER (WHERE "verifiedAt">=${utc(from)} AND "verifiedAt"<${utc(to)})::int verified,
        count(*) FILTER (WHERE "revokedAt">=${utc(from)} AND "revokedAt"<${utc(to)})::int revoked
      FROM "MonetizationPurchase" WHERE environment='PRODUCTION'
      AND (("verifiedAt">=${utc(from)} AND "verifiedAt"<${utc(to)}) OR ("revokedAt">=${utc(from)} AND "revokedAt"<${utc(to)}))
      ${q.platform ? Prisma.sql`AND platform=${q.platform}` : Prisma.empty}
      GROUP BY platform ORDER BY platform` : null;
    const economy = globalScope ? await tx.$queryRaw`
      SELECT "sourceType" source,"transactionType" kind,count(*)::int transactions,sum(amount)::float8 sc
      FROM "CurrencyTransaction" WHERE "createdAt">=${from.toISOString()}::timestamptz AND "createdAt"<${to.toISOString()}::timestamptz AND "synchronizationStatus"='SERVER_CONFIRMED'
      GROUP BY "sourceType","transactionType" ORDER BY source,kind` : null;
    const rewards = globalScope ? await tx.rewardedAdGrant.groupBy({
      by:['rewardType'],where:{grantedAt:{gte:from,lt:to},status:'GRANTED'},_count:{_all:true},_sum:{rewardAmount:true},
    }) : null;
    const notifications = globalScope ? await tx.notificationDeliveryEvent.groupBy({
      by:['event'],where:{createdAt:{gte:from,lt:to}},_count:{_all:true},
    }) : null;
    const matchmaking = globalScope ? await tx.matchSession.groupBy({
      by:['kind','botDifficulty'],where:{createdAt:{gte:from,lt:to}},_count:{_all:true},
    }) : null;
    const officialDaily = globalScope ? await tx.dailyCompetitionCompletion.count({where:{completedAt:{gte:from,lt:to}}}) : null;
    const officialManaged = globalScope ? await tx.$queryRaw`
      SELECT c.kind,count(*)::int attempts,count(DISTINCT a."playerId")::int participants,
        count(*) FILTER (WHERE r.status='ACCEPTED')::int accepted
      FROM "ManagedChallengeAttempt" a JOIN "ManagedChallenge" c ON c.id=a."challengeId"
      JOIN "CompetitiveRun" r ON r.id=a."runId"
      WHERE a."createdAt">=${utc(from)} AND a."createdAt"<${utc(to)} GROUP BY c.kind ORDER BY c.kind` : null;
    const season = globalScope ? await tx.$queryRaw`
      SELECT v."seasonId",count(DISTINCT v."playerId")::int participants
      FROM "RankedRatingEvent" v JOIN "CompetitiveRun" r ON r.id=v."competitiveRunId"
      WHERE v."createdAt">=${utc(from)} AND v."createdAt"<${utc(to)} AND v."seasonId" IS NOT NULL
      AND v."eventKind"='match' AND r.status='ACCEPTED' GROUP BY v."seasonId" ORDER BY v."seasonId"` : null;
    const population = globalScope ? {real:await tx.player.count({where:{deletingAt:null}}),
      synthetic:await tx.botPlayer.count(),active_synthetic:await tx.botPlayer.count({where:{active:true}})} : null;
    return {
      economy:metric(economy,'Server-confirmed SC ledger'),
      purchases:metric(purchases,'Production store verification and revocation timestamps; revocation is not a refund receipt'),
      purchase_conversion:unavailable('Verified purchase records do not have an attributable offer exposure denominator'),
      verified_refunds:unavailable('Refund settlement is not separately recorded'),
      ad_rewards:metric(rewards,'Verified server reward grants'),
      notification_events:metric(notifications,'Server notification event log'),
      notification_conversion:unavailable('Notification outcomes lack server-confirmed conversion attribution'),
      matchmaking:metric(matchmaking,'Server match sessions'),
      daily_completions:metric(officialDaily,'Verified official daily completions'),
      managed_challenges:metric(officialManaged,'Official managed challenge attempts'),
      season_participants:metric(season,'Verified ranked season match events'),
      population:metric(population,'Current PostgreSQL inventory; synthetic accounts excluded from real-player counts'),
    };
  }

  /** Client-reported casual play (offline modes); ranked, daily, duels and other server-verified modes are counted apart. */
  private async minigames(tx: Prisma.TransactionClient,from:Date,to:Date,where:Prisma.Sql) {
    type Row = {game:string;plays:number;successes:number;failures:number;timeouts:number;abandoned:number;selected:number;
      repeated:number;sequence_samples:number;tutorials:number;hints:number;samples:number;p50:number|null;p95:number|null;
      casual_plays:number;casual_successes:number;casual_abandoned:number;practice_plays:number;competitive_plays:number;casual_p50:number|null};
    const rows = await tx.$queryRaw<Row[]>`
      WITH events AS (
        SELECT e.* FROM "AnalyticsEvent" e JOIN "Player" p ON p.id=e."playerId"
        WHERE e.game IS NOT NULL AND e."occurredAt">=${utc(from)} AND e."occurredAt"<${utc(to)} ${where}
      ), sequence AS (
        SELECT game,lag(game) OVER (PARTITION BY "playerId","sessionId" ORDER BY "occurredAt",id) previous
        FROM events WHERE type='minigame_selected'
      )
      SELECT e.game,
        count(*) FILTER (WHERE type='minigame_outcome')::int plays,
        count(*) FILTER (WHERE outcome='success')::int successes,
        count(*) FILTER (WHERE outcome='failed')::int failures,
        count(*) FILTER (WHERE outcome='timeout')::int timeouts,
        count(*) FILTER (WHERE outcome='abandoned')::int abandoned,
        count(*) FILTER (WHERE type='minigame_selected')::int selected,
        (SELECT count(*)::int FROM sequence s WHERE s.game=e.game AND s.previous=e.game) repeated,
        (SELECT count(*)::int FROM sequence s WHERE s.game=e.game AND s.previous IS NOT NULL) sequence_samples,
        count(*) FILTER (WHERE type='minigame_outcome' AND mode IN (${Prisma.join(CASUAL)}))::int casual_plays,
        count(*) FILTER (WHERE type='minigame_outcome' AND outcome='success' AND mode IN (${Prisma.join(CASUAL)}))::int casual_successes,
        count(*) FILTER (WHERE type='minigame_outcome' AND outcome='abandoned' AND mode IN (${Prisma.join(CASUAL)}))::int casual_abandoned,
        count(*) FILTER (WHERE type='minigame_outcome' AND mode='practice')::int practice_plays,
        count(*) FILTER (WHERE type='minigame_outcome' AND mode NOT IN (${Prisma.join(CASUAL)}))::int competitive_plays,
        percentile_cont(0.5) WITHIN GROUP (ORDER BY "reactionMs") FILTER (WHERE mode IN (${Prisma.join(CASUAL)})) casual_p50,
        count(*) FILTER (WHERE stage='tutorial')::int tutorials,
        count(*) FILTER (WHERE stage='hint')::int hints,
        count("reactionMs")::int samples,
        percentile_cont(0.5) WITHIN GROUP (ORDER BY "reactionMs") p50,
        percentile_cont(0.95) WITHIN GROUP (ORDER BY "reactionMs") p95
      FROM events e GROUP BY e.game ORDER BY selected DESC,e.game`;
    const difficulty = await tx.$queryRaw`
      SELECT e.game,e.difficulty,e.outcome,count(*)::int plays FROM "AnalyticsEvent" e JOIN "Player" p ON p.id=e."playerId"
      WHERE e.type='minigame_outcome' AND e."occurredAt">=${utc(from)} AND e."occurredAt"<${utc(to)} ${where}
      GROUP BY e.game,e.difficulty,e.outcome ORDER BY e.game,e.difficulty,e.outcome`;
    const diversity = await this.diversity(tx,from,to,where);
    const selected = rows.reduce((sum,row)=>sum+row.selected,0);
    return {source:collected,status:rows.length ? 'measured' : 'unavailable',items:rows.map(row=>({
      ...row,family:MINIGAME_CATALOG[row.game as keyof typeof MINIGAME_CATALOG]?.family ?? null,
      mechanic:MINIGAME_CATALOG[row.game as keyof typeof MINIGAME_CATALOG]?.mechanic ?? null,success_rate:countRate(row.successes,row.plays),
      casual_success_rate:countRate(row.casual_successes,row.casual_plays),casual_abandonment_rate:countRate(row.casual_abandoned,row.casual_plays),failure_rate:countRate(row.failures,row.plays),
      timeout_rate:countRate(row.timeouts,row.plays),abandonment_rate:countRate(row.abandoned,row.plays),
      selection_frequency:countRate(row.selected,selected),repetition_rate:countRate(row.repeated,row.sequence_samples),
      recommendations:[
        ...(row.plays>=100 && row.timeouts/row.plays>=0.25 ? [{action:'REVIEW_TIMING_BY_DIFFICULTY',based_on:{plays:row.plays,timeouts:row.timeouts}}] : []),
        ...(row.sequence_samples>=100 && row.repeated/row.sequence_samples>=0.30
          ? [{action:'REVIEW_CASUAL_SELECTION_WEIGHTS',based_on:{samples:row.sequence_samples,repeated:row.repeated}}] : []),
      ],
    })),difficulty,diversity};
  }

  /** OS-46 Game Diversity Analytics: what the rotation did on real devices. Every rate is null until it has samples. */
  private async diversity(tx: Prisma.TransactionClient,from:Date,to:Date,where:Prisma.Sql) {
    type Totals = {selections:number;players:number;sessions:number;unique_games:number;repeated_10:number;repeated_mechanic:number;
      family_streaks:number;fingerprints:number;repeated_fingerprints:number;reporting:number;rejected:number;
      unique_games_per_session:number|null};
    const picks = Prisma.sql`
      WITH catalog(game,family,mechanic) AS (VALUES ${catalogRows}), picks AS (
        SELECT e."playerId",e."sessionId",e.game,c.family,c.mechanic,e.fingerprint,e.relaxed,e.rejected,
          lag(c.mechanic) OVER w previous_mechanic,lag(c.family) OVER w family_1,lag(c.family,2) OVER w family_2,
          array_agg(e.game::text) OVER (w ROWS BETWEEN 10 PRECEDING AND 1 PRECEDING) recent,
          CASE WHEN e.fingerprint IS NULL THEN NULL ELSE row_number() OVER
            (PARTITION BY e."playerId",e."sessionId",e.game,e.fingerprint ORDER BY e."occurredAt",e.id) END question_shown
        FROM "AnalyticsEvent" e JOIN "Player" p ON p.id=e."playerId" JOIN catalog c ON c.game=e.game
        WHERE e.type='minigame_selected' AND e.mode IN (${Prisma.join(ROTATED)})
          AND e."occurredAt">=${utc(from)} AND e."occurredAt"<${utc(to)} ${where}
        WINDOW w AS (PARTITION BY e."playerId" ORDER BY e."occurredAt",e.id))`;
    const [totals] = await tx.$queryRaw<Totals[]>`${picks}
      SELECT count(*)::int selections,count(DISTINCT "playerId")::int players,count(DISTINCT ("playerId","sessionId"))::int sessions,
        count(DISTINCT game)::int unique_games,count(*) FILTER (WHERE game=ANY(recent))::int repeated_10,
        count(*) FILTER (WHERE mechanic=previous_mechanic)::int repeated_mechanic,
        count(*) FILTER (WHERE family=family_1 AND family=family_2)::int family_streaks,
        count(fingerprint)::int fingerprints,count(*) FILTER (WHERE question_shown>1)::int repeated_fingerprints,
        count(rejected)::int reporting,coalesce(sum(rejected),0)::int rejected,
        (SELECT avg(games)::float FROM (SELECT count(DISTINCT game) games FROM picks GROUP BY "playerId","sessionId") s) unique_games_per_session
      FROM picks`;
    const categories = await tx.$queryRaw<Array<{family:string;selections:number;games:number}>>`${picks}
      SELECT family,count(*)::int selections,count(DISTINCT game)::int games FROM picks GROUP BY family ORDER BY selections DESC,family`;
    const relaxed = await tx.$queryRaw<Array<{reason:string;selections:number}>>`${picks}
      SELECT relaxed reason,count(*)::int selections FROM picks WHERE relaxed IS NOT NULL GROUP BY relaxed ORDER BY selections DESC,relaxed`;
    const [outcomes] = await tx.$queryRaw<Array<{plays:number;abandoned:number;average_reaction_ms:number|null}>>`
      SELECT count(*)::int plays,count(*) FILTER (WHERE e.outcome='abandoned')::int abandoned,avg(e."reactionMs")::float average_reaction_ms
      FROM "AnalyticsEvent" e JOIN "Player" p ON p.id=e."playerId"
      WHERE e.type='minigame_outcome' AND e.mode IN (${Prisma.join(ROTATED)})
        AND e."occurredAt">=${utc(from)} AND e."occurredAt"<${utc(to)} ${where}`;
    const t = totals!, o = outcomes!;
    return {source:collected,status:t.selections ? 'measured' : 'unavailable',catalog_games:Object.keys(MINIGAME_CATALOG).length,
      ...t,...o,repetition_rate:countRate(t.repeated_10,t.selections),mechanic_repetition_rate:countRate(t.repeated_mechanic,t.selections),
      category_streak_rate:countRate(t.family_streaks,t.selections),
      challenge_variation_rate:countRate(t.fingerprints-t.repeated_fingerprints,t.fingerprints),
      failed_generation_rate:countRate(t.rejected,t.rejected+t.reporting),completion_rate:countRate(o.plays-o.abandoned,o.plays),
      categories:categories.map(row=>({...row,share:countRate(row.selections,t.selections)})),
      relaxed:relaxed.map(row=>({...row,share:countRate(row.selections,t.reporting)}))};
  }
}
