import { createHmac, randomBytes } from 'node:crypto';
import { Injectable } from '@nestjs/common';
import { Prisma, type ManagedChallenge } from '@prisma/client';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { invalid, managedDefinition, type ManagedRules } from './managed-rules';

const rewardCatalogFilter = { enabled: true, priceSc: 0, unlockPolicy: 'SEASON_REWARD' } as const;
const order = { id: 'asc' } as const;
type Tx = Prisma.TransactionClient;
const json = (value: object) => value as Prisma.InputJsonValue;
const closed = () => new ApiError(409,'CHALLENGE_CLOSED','This official challenge is not accepting attempts.');

@Injectable()
export class ManagedChallengeService {
  constructor(private readonly db: PrismaService, private readonly config: Config) {}

  list(cursor: string | undefined, limit = 25) {
    return this.page(this.db, cursor, limit);
  }

  async publicList(cursor: string | undefined, limit = 25) {
    this.config.require('FEATURE_MANAGED_CHALLENGES');
    const now = new Date();
    return this.page(this.db, cursor, limit, {status:'ACTIVE',startsAt:{lte:now},endsAt:{gt:now}});
  }

  private async page(db: Tx | PrismaService, cursor: string | undefined, limit: number, where: Prisma.ManagedChallengeWhereInput = {}) {
    const take = Math.max(1, Math.min(100, limit));
    const rows = await db.managedChallenge.findMany({where:{...where,...(cursor ? {id:{gt:cursor}} : {})}, orderBy:order,take:take+1});
    return {items:rows.slice(0,take),next_cursor:rows.length > take ? rows[take-1]!.id : null};
  }

  async detail(id: string) {
    const challenge = await this.must(this.db,id);
    const [revisions, metrics] = await Promise.all([
      this.db.managedChallengeRevision.findMany({where:{challengeId:id},orderBy:{version:'desc'},take:50,omit:{officialSeed:true}}),
      this.metrics(id),
    ]);
    return {challenge,revisions,metrics};
  }

  async metrics(id: string) {
    const [[counts], outcomes, rewards] = await Promise.all([
      this.db.$queryRaw<{participants:bigint;completed:bigint}[]>`
        SELECT count(DISTINCT a."playerId") AS participants,
          count(DISTINCT a."playerId") FILTER (WHERE r.status='ACCEPTED') AS completed
        FROM "ManagedChallengeAttempt" a JOIN "CompetitiveRun" r ON r.id=a."runId"
        WHERE a."challengeId"=${id}::uuid`,
      this.db.$queryRaw<{status:string;count:bigint}[]>`
        SELECT CASE WHEN r.status IN ('PENDING','STARTED') AND r."expiresAt" <= now()
          THEN 'EXPIRED' ELSE r.status END AS status,count(*) AS count
        FROM "ManagedChallengeAttempt" a JOIN "CompetitiveRun" r ON r.id=a."runId"
        WHERE a."challengeId"=${id}::uuid GROUP BY 1`,
      this.db.managedChallengeReward.groupBy({by:['status'],where:{challengeId:id},_count:{_all:true},_sum:{sc:true}}),
    ]);
    const participants = Number(counts?.participants ?? 0);
    const completed = Number(counts?.completed ?? 0);
    const attempts = outcomes.reduce((sum,row)=>sum+Number(row.count),0);
    return {status:'measured',participants,completed,completion_rate:participants ? completed/participants : null,
      abandonment_rate:attempts ? Number(outcomes.find(row=>row.status==='ABANDONED')?.count ?? 0)/attempts : null,
      attempts:outcomes.map(row=>({...row,count:Number(row.count)})),rewards};
  }

  async preview(id: string) {
    const {rules: raw} = await this.must(this.db,id);
    const rules = raw as unknown as ManagedRules;
    return {sc_per_completion:rules.sc,cosmetics:rules.cosmetics,
      maximum_sc:rules.sc * rules.participant_limit, qualifying_rounds:rules.min_correct, eligible_audience:'unavailable'};
  }

  async create(tx: Tx, body: Record<string,unknown>) {
    const input = managedDefinition(body);
    await this.checkReferences(tx,input);
    const row = await tx.managedChallenge.create({data:{...input,rules:json(input.rules)}});
    await this.recordVersion(tx,row);
    return row;
  }

  async edit(tx: Tx, id: string, body: Record<string,unknown>) {
    const before = await this.lock(tx,id);
    if (before.status !== 'DRAFT') throw new ApiError(409,'CHALLENGE_FROZEN','Only a draft can be edited.');
    const input = managedDefinition(body);
    await this.checkReferences(tx,input);
    const row = await tx.managedChallenge.update({where:{id},data:{...input,rules:json(input.rules),version:{increment:1}}});
    await this.recordVersion(tx,row);
    return row;
  }

  async duplicate(tx: Tx, id: string, body: Record<string,unknown>) {
    const source = await this.must(tx,id);
    if (Object.keys(body).some(key=>!['title','starts_at','ends_at'].includes(key))) invalid('Only the title and dates can change when duplicating.');
    return this.create(tx,{kind:source.kind,rules:source.rules,...body});
  }

  async transition(tx: Tx, id: string, status: string, now = new Date()) {
    // All scheduling writes share the same overlap lock. Player admission locks only the challenge row.
    await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext('os43f:challenge-schedule'))`;
    const row = await this.lock(tx,id);
    if (status === 'SCHEDULED' && row.status === 'DRAFT' && row.startsAt > now) {
      this.config.require('FEATURE_MANAGED_CHALLENGES');
      await this.checkReferences(tx,{...row,rules:row.rules as unknown as ManagedRules});
      if (row.kind !== 'SPECIAL_EVENT' && await tx.managedChallenge.findFirst({where:{
        id:{not:id},kind:row.kind,status:{in:['SCHEDULED','ACTIVE']},
        startsAt:{lt:row.endsAt},endsAt:{gt:row.startsAt},
      }})) throw new ApiError(409,'CHALLENGE_OVERLAP','An official challenge of this kind already occupies that window.');
    } else if (status === 'CANCELLED' && ['DRAFT','SCHEDULED'].includes(row.status)
      && (row.status === 'DRAFT' || row.startsAt > now)) {
      if (await tx.managedChallengeAttempt.count({where:{challengeId:id}})) throw closed();
    } else if (!(status === 'ARCHIVED' && row.status === 'COMPLETED')) throw closed();
    return tx.managedChallenge.update({where:{id},data:{status}});
  }

  async admit(tx: Tx, id: string, playerId: string, client: string, practice: boolean, key: string, now: Date) {
    const row = await this.lock(tx,id);
    const replay = !practice ? await tx.managedChallengeAttempt.findUnique({
      where:{challengeId_playerId_idempotencyKey:{challengeId:id,playerId,idempotencyKey:key}},
      include:{run:true},
    }) : null;
    if (replay) return {row,replay:replay.run};
    this.config.require('FEATURE_MANAGED_CHALLENGES');
    const admissionTime = new Date(Math.max(now.valueOf(), Date.now()));
    if (row.status !== 'ACTIVE' || row.startsAt > admissionTime || row.endsAt <= admissionTime) throw closed();
    const rules = row.rules as unknown as ManagedRules;
    const compare = (version: string) => version.split('.').reduce((n,v)=>n*1000+Number(v),0);
    if (!/^\d{1,3}\.\d{1,3}\.\d{1,3}$/.test(client) || compare(client) < compare(rules.min_client_version)) {
      throw new ApiError(409,'CHALLENGE_CLIENT_VERSION','A compatible client is required.');
    }
    if (rules.season_id && !await tx.competitiveSeason.findFirst({
      where:{id:rules.season_id,status:'ACTIVE',startsAt:{lte:admissionTime},endsAt:{gt:admissionTime}},select:{id:true},
    })) throw closed();
    const revision = await tx.managedChallengeRevision.findUniqueOrThrow({
      where:{challengeId_version:{challengeId:id,version:row.version}},select:{officialSeed:true},
    });
    const seed = practice ? createHmac('sha256',revision.officialSeed).update('practice').digest('hex').slice(0,32)
      : revision.officialSeed;
    if (practice) return {row,replay:null,seed};
    const [player, previous, ranked] = await Promise.all([
      tx.player.findFirst({where:{id:playerId,deletingAt:null},select:{id:true}}),
      tx.managedChallengeAttempt.count({where:{challengeId:id,playerId}}),
      rules.season_id
        ? tx.seasonPlayerRating.findUnique({where:{seasonId_playerId:{seasonId:rules.season_id,playerId}},select:{verifiedMatches:true}})
        : tx.rankedRating.findUnique({where:{playerId},select:{totalMatches:true}}),
    ]);
    const verified = ranked && ('verifiedMatches' in ranked ? ranked.verifiedMatches : ranked.totalMatches);
    if (!player || (verified ?? 0) < rules.min_ranked_matches || (rules.season_id && !ranked)) {
      throw new ApiError(403,'CHALLENGE_INELIGIBLE','The player does not meet the official eligibility rules.');
    }
    if (previous >= rules.attempt_limit) throw new ApiError(409,'CHALLENGE_ATTEMPT_LIMIT','The official attempt limit was reached.');
    if (!previous) {
      const [count] = await tx.$queryRaw<{n:bigint}[]>`SELECT count(DISTINCT "playerId") AS n
        FROM "ManagedChallengeAttempt" WHERE "challengeId"=${id}::uuid`;
      if (Number(count?.n ?? 0) >= rules.participant_limit) throw new ApiError(409,'CHALLENGE_FULL','The participant limit was reached.');
    }
    return {row,replay:null,seed};
  }

  async qualifyingCompletion(tx: Tx, runId: string, score: number) {
    const attempt = await tx.managedChallengeAttempt.findUnique({where:{runId},include:{challenge:true}});
    if (!attempt || attempt.version !== attempt.challenge.version) return false;
    const rules = attempt.challenge.rules as unknown as ManagedRules;
    if (score < rules.min_correct) return false;
    if (!rules.sc && !rules.cosmetics.length) return true;
    await tx.managedChallengeReward.createMany({data:{
      challengeId:attempt.challengeId,playerId:attempt.playerId,runId,sc:rules.sc,cosmetics:rules.cosmetics,
    },skipDuplicates:true});
    return true;
  }

  async reconcile(now = new Date()) {
    await this.advance({status:{in:['SCHEDULED','ACTIVE']},endsAt:{lte:now}},'COMPLETED');
    if (this.config.enabled('FEATURE_MANAGED_CHALLENGES')) {
      await this.advance({status:'SCHEDULED',startsAt:{lte:now},endsAt:{gt:now}},'ACTIVE');
    }
    const pending = await this.db.managedChallengeReward.findMany({where:{status:'PENDING'},orderBy:{createdAt:'asc'},take:50});
    for (const {challengeId,playerId} of pending) {
      try {
        await this.db.$transaction(tx=>this.grant(tx,challengeId,playerId));
      } catch {
        // No grant is committed on failure. Status changes only if another worker has not granted it.
        await this.db.managedChallengeReward.updateMany({where:{challengeId,playerId,status:'PENDING'},
          data:{status:'FAILED',failureCode:'GRANT_FAILED'}});
      }
    }
  }

  private async advance(where: Prisma.ManagedChallengeWhereInput, status: 'COMPLETED' | 'ACTIVE') {
    const batch = await this.db.managedChallenge.findMany({where,select:{id:true},orderBy:order,take:100});
    if (batch.length) await this.db.managedChallenge.updateMany({
      where:{...where,id:{in:batch.map(row=>row.id)}},data:{status},
    });
  }

  async failures(id: string, cursor?: string) {
    const rows = await this.db.managedChallengeReward.findMany({where:{challengeId:id,status:'FAILED',
      ...(cursor ? {playerId:{gt:cursor}} : {})},orderBy:{playerId:'asc'},take:51});
    return {items:rows.slice(0,50),next_cursor:rows.length > 50 ? rows[49]!.playerId : null};
  }

  async retry(tx: Tx, id: string, playerId: string) {
    const changed = await tx.managedChallengeReward.updateMany({where:{challengeId:id,playerId,status:'FAILED'},
      data:{status:'PENDING',failureCode:null}});
    if (!changed.count) throw new ApiError(409,'CHALLENGE_REWARD_NOT_FAILED','Only failed rewards can be queued again.');
    return {challenge_id:id,player_id:playerId,status:'PENDING'};
  }

  private async grant(tx: Tx, challengeId: string, playerId: string) {
    const [pending] = await tx.$queryRaw<{status:string}[]>`SELECT status FROM "ManagedChallengeReward"
      WHERE "challengeId"=${challengeId}::uuid AND "playerId"=${playerId}::uuid FOR UPDATE`;
    if (pending?.status !== 'PENDING') return;
    const key = {challengeId_playerId:{challengeId,playerId}};
    const reward = await tx.managedChallengeReward.findUniqueOrThrow({where:key});
    const player = await tx.player.findFirst({where:{id:playerId,deletingAt:null},select:{id:true}});
    const run = await tx.competitiveRun.findFirst({where:{id:reward.runId,playerId,status:'ACCEPTED'},select:{id:true}});
    if (!player || !run) throw new Error('Reward eligibility no longer holds.');
    const cosmetics = reward.cosmetics as string[];
    const items = await tx.cosmeticCatalogItem.findMany({where:{id:{in:cosmetics},...rewardCatalogFilter}});
    if (items.length !== cosmetics.length) throw new Error('Reward catalog changed.');
    const ledger = `managed-challenge:${challengeId}`;
    if (reward.sc) {
      await tx.currencyWallet.upsert({where:{playerId},create:{playerId},update:{}});
      await tx.$queryRaw`SELECT "playerId" FROM "CurrencyWallet" WHERE "playerId"=${playerId}::uuid FOR UPDATE`;
      const written = await tx.currencyTransaction.createMany({data:{playerId,id:ledger,
        amount:reward.sc,transactionType:'EARN',sourceType:'managed_challenge',sourceId:challengeId,
        synchronizationStatus:'SERVER_CONFIRMED'},skipDuplicates:true});
      if (written.count) await tx.currencyWallet.update({where:{playerId},
        data:{balance:{increment:reward.sc},revision:{increment:1}}});
    }
    if (items.length) await tx.cosmeticEntitlement.createMany({data:items.map(item=>({
      playerId,cosmeticId:item.id,catalogVersion:item.catalogVersion,
      acquisitionSource:'managed_challenge',sourceTransactionId:ledger,ownershipScope:'SERVER_CONFIRMED',
    })),skipDuplicates:true});
    await tx.managedChallengeReward.update({where:key,data:{status:'GRANTED',grantedAt:new Date()}});
  }

  private async recordVersion(tx: Tx, row: ManagedChallenge) {
    await tx.managedChallengeRevision.create({data:{challengeId:row.id,version:row.version,officialSeed:randomBytes(16).toString('hex'),
      definition:json({kind:row.kind,title:row.title,rules:row.rules,starts_at:row.startsAt.toISOString(),ends_at:row.endsAt.toISOString()})}});
  }

  private async checkReferences(db: Tx, input: {startsAt: Date; endsAt: Date; rules: ManagedRules}) {
    if (input.rules.sc) this.config.require('FEATURE_SOFT_CURRENCY');
    if (input.rules.cosmetics.length && await db.cosmeticCatalogItem.count({where:{
      id:{in:input.rules.cosmetics},...rewardCatalogFilter,
    }}) !== input.rules.cosmetics.length) invalid('Only enabled, non-purchase season reward cosmetics are supported.');
    if (input.rules.season_id) {
      const season = await db.competitiveSeason.findFirst({where:{id:input.rules.season_id,
        status:{in:['SCHEDULED','ACTIVE']},startsAt:{lte:input.startsAt},endsAt:{gte:input.endsAt}}});
      if (!season) invalid('The mission must fit inside a scheduled or active season.');
    }
  }

  private async must(db: Tx | PrismaService,id: string) {
    const row = await db.managedChallenge.findUnique({where:{id}});
    if (!row) throw new ApiError(404,'CHALLENGE_NOT_FOUND','Challenge not found.');
    return row;
  }

  private async lock(tx: Tx,id: string) {
    await tx.$queryRaw`SELECT id FROM "ManagedChallenge" WHERE id=${id}::uuid FOR UPDATE`;
    return this.must(tx,id);
  }
}
