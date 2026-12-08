import { Body, Controller, Get, Param, ParseUUIDPipe, Patch, Post, Query } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { IsIn, IsObject, IsUUID } from 'class-validator';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { BotsService } from '../bots/bots.service';
import { Config } from '../config/config';
import { ManagedChallengeService } from '../challenges/managed.service';
import { CHALLENGE_TEMPLATES } from '../challenges/managed-rules';
import { Admin, Mutation, UUID } from './admin.controller';
import { AdminAuditService } from './admin-audit.service';
import { RequirePermission, Actor, type AdminActor } from './admin-context';
import { DaysQuery, PageQuery, ReasonDto } from './admin.dto';

class BotStateDto extends ReasonDto {
  @IsIn(['ACTIVE','INACTIVE','RETIRED']) status!: string;
}
class DefinitionDto extends ReasonDto {
  @IsObject() definition!: Record<string,unknown>;
}
class ChallengeStateDto extends ReasonDto {
  @IsIn(['SCHEDULED','CANCELLED','ARCHIVED']) status!: string;
}
class RewardRetryDto extends ReasonDto {
  @IsUUID() player_id!: string;
}

@Controller('admin')
@Admin('competition-liveops')
export class AdminLiveOpsController {
  constructor(private readonly db: PrismaService, private readonly config: Config, private readonly bots: BotsService,
    private readonly challenges: ManagedChallengeService, private readonly audit: AdminAuditService) {}

  @Post('bots/:id/status') @Mutation('bots.write')
  async botState(@Actor() actor: AdminActor,@Param('id',UUID) id: string,@Body() body: BotStateDto) {
    const result = await this.db.$transaction(async tx=>{
      await tx.$queryRaw`SELECT id FROM "BotPlayer" WHERE id=${id}::uuid FOR UPDATE`;
      const before = await tx.botPlayer.findUnique({where:{id}});
      if (!before) throw new ApiError(404,'BOT_NOT_FOUND','Bot not found.');
      if (before.retiredAt) throw new ApiError(409,'BOT_RETIRED','Retired bots cannot be reactivated.');
      const next = await this.bots.setActive(id,body.status==='ACTIVE',tx,body.status==='RETIRED');
      await this.audit.record(actor,{action:'BOT_STATE_CHANGED',targetType:'BOT',targetId:id,
        previous:{active:before.active},next:{active:next.active,retired_at:next.retiredAt},reason:body.reason},tx);
      return {...next,synthetic:true};
    });
    await this.bots.invalidateBoards();
    return result;
  }

  @Get('matchmaking/metrics') @RequirePermission('analytics.read')
  async matchmaking(@Query() query: DaysQuery) {
    const days = Math.min(90,query.days ?? 7);
    const from = new Date(Date.now()-days*86_400_000);
    const [matches, tickets, latency] = await Promise.all([
      this.db.matchSession.groupBy({by:['kind','botDifficulty'],where:{createdAt:{gte:from}},_count:{_all:true}}),
      this.db.matchTicket.groupBy({by:['state'],where:{createdAt:{gte:from},policy:{not: Prisma.DbNull}},_count:{_all:true}}),
      this.db.$queryRaw<{ms:number|null}[]>`SELECT avg(extract(epoch FROM (s."createdAt"-t."createdAt"))*1000)::float8 AS ms
        FROM "MatchTicket" t JOIN "MatchSession" s ON s.id=t."sessionId"
        WHERE t."createdAt">=${from} AND t."policy" IS NOT NULL AND t.state IN ('MATCH_FOUND','AI_FALLBACK')`,
    ]);
    const terminal = tickets.filter(row=>row.state !== 'SEARCHING').reduce((n,row)=>n+row._count._all,0);
    const fallback = tickets.find(row=>row.state === 'AI_FALLBACK')?._count._all ?? 0;
    return {status:'measured',since:from,matches,tickets,average_matched_search_ms:latency[0]?.ms ?? null,
      ai_fallback_rate:terminal ? fallback/terminal : null, fallback_rate_scope:'terminal versioned Quick Match tickets',
      ranked_ai_rp:this.config.enabled('FEATURE_AI_RANKED_MATCHES')};
  }

  @Get('challenges/templates') @RequirePermission('challenges.read')
  templates() { return {items:CHALLENGE_TEMPLATES}; }

  @Get('challenges/managed') @RequirePermission('challenges.read')
  list(@Query() query: PageQuery,@Query('cursor',new ParseUUIDPipe({optional:true})) cursor?: string) {
    return this.challenges.list(cursor,query.limit);
  }

  @Get('challenges/managed/:id') @RequirePermission('challenges.read')
  detail(@Param('id',UUID) id: string) { return this.challenges.detail(id); }

  @Get('challenges/managed/:id/reward-preview') @RequirePermission('challenges.read')
  preview(@Param('id',UUID) id: string) { return this.challenges.preview(id); }

  @Get('challenges/managed/:id/reward-failures') @RequirePermission('challenges.rewards.retry')
  failures(@Param('id',UUID) id: string,@Query('cursor',new ParseUUIDPipe({optional:true})) cursor?: string) {
    return this.challenges.failures(id,cursor);
  }

  @Post('challenges/managed') @Mutation('challenges.write')
  create(@Actor() actor: AdminActor,@Body() body: DefinitionDto) {
    return this.db.$transaction(async tx=>{
      const row = await this.challenges.create(tx,body.definition);
      await this.audit.record(actor,{action:'CHALLENGE_CREATED',targetType:'CHALLENGE',targetId:row.id,next:row,reason:body.reason},tx);
      return row;
    });
  }

  @Patch('challenges/managed/:id') @Mutation('challenges.write')
  edit(@Actor() actor: AdminActor,@Param('id',UUID) id: string,@Body() body: DefinitionDto) {
    return this.db.$transaction(async tx=>{
      const row = await this.challenges.edit(tx,id,body.definition);
      await this.audit.record(actor,{action:'CHALLENGE_EDITED',targetType:'CHALLENGE',targetId:id,next:row,reason:body.reason},tx);
      return row;
    });
  }

  @Post('challenges/managed/:id/duplicate') @Mutation('challenges.write')
  duplicate(@Actor() actor: AdminActor,@Param('id',UUID) id: string,@Body() body: DefinitionDto) {
    return this.db.$transaction(async tx=>{
      const row = await this.challenges.duplicate(tx,id,body.definition);
      await this.audit.record(actor,{action:'CHALLENGE_DUPLICATED',targetType:'CHALLENGE',targetId:row.id,next:{source:id,definition:row},reason:body.reason},tx);
      return row;
    });
  }

  @Post('challenges/managed/:id/status') @Mutation('challenges.write')
  transition(@Actor() actor: AdminActor,@Param('id',UUID) id: string,@Body() body: ChallengeStateDto) {
    return this.db.$transaction(async tx=>{
      const row = await this.challenges.transition(tx,id,body.status);
      await this.audit.record(actor,{action:`CHALLENGE_${body.status}`,targetType:'CHALLENGE',targetId:id,next:{status:row.status},reason:body.reason},tx);
      return row;
    });
  }

  @Post('challenges/managed/:id/retry-reward') @Mutation('challenges.rewards.retry')
  retry(@Actor() actor: AdminActor,@Param('id',UUID) id: string,@Body() body: RewardRetryDto) {
    return this.db.$transaction(async tx=>{
      const result = await this.challenges.retry(tx,id,body.player_id);
      await this.audit.record(actor,{action:'CHALLENGE_REWARD_RETRY',targetType:'CHALLENGE',targetId:id,next:result,reason:body.reason},tx);
      return result;
    });
  }
}
