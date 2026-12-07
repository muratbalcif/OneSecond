import { Body, Controller, Get, Headers, Param, Post, Query } from '@nestjs/common';
import { Type } from 'class-transformer';
import { IsIn, IsInt, IsOptional, IsUUID, Matches, Max, Min } from 'class-validator';
import { AnalyticsService, type AnalyticsQuery } from '../analytics/analytics.service';
import { DAY, LOCALES, MODES, PLATFORMS, VERSION } from '../analytics/event-schema';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { RISK_CODES, type RiskCode } from '../competitive-runs/risk';
import { utc } from '../notifications/push.service';
import { Admin, Mutation, UUID } from './admin.controller';
import { Actor, RequirePermission, type AdminActor } from './admin-context';
import { AdminAuditService } from './admin-audit.service';
import { DaysQuery, PlayerMessageDto, ReasonDto } from './admin.dto';
import { AdminOpsService } from './admin-ops.service';

const timestamp = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{3})?Z$/;
class AnalyticsQueryDto implements AnalyticsQuery {
  @IsOptional() @Matches(timestamp) from?: string;
  @IsOptional() @Matches(timestamp) to?: string;
  @IsOptional() @IsIn(PLATFORMS) platform?: string;
  @IsOptional() @IsIn(LOCALES) locale?: string;
  @IsOptional() @Matches(VERSION) app_version?: string;
  @IsOptional() @IsIn(MODES) mode?: string;
  @IsOptional() @Type(()=>Number) @IsInt() @Min(1) @Max(10) difficulty?: number;
}

class RisksQuery extends DaysQuery {
  @IsOptional() @IsIn(RISK_CODES) code?: RiskCode;
  @IsOptional() @IsIn(['PENDING','CLEARED','CONFIRMED']) status?: string;
  @IsOptional() @Matches(/^[a-f0-9-]{36}:[A-Z_]{3,40}$/) cursor?: string;
  @IsOptional() @Type(()=>Number) @IsInt() @Min(1) @Max(100) limit?: number;
}
class RiskDecisionDto extends ReasonDto {
  @IsIn(RISK_CODES) code!: RiskCode;
  @IsIn(['CLEAR','CONFIRM']) decision!: 'CLEAR'|'CONFIRM';
}
class ReportWarningDto extends PlayerMessageDto {
  @IsUUID() confirm!: string;
}

@Controller('admin')
@Admin('analytics-integrity')
export class AdminAnalyticsController {
  constructor(private readonly reports: AnalyticsService, private readonly db: PrismaService,
    private readonly audit: AdminAuditService, private readonly ops: AdminOpsService) {}

  @Get('analytics/overview') @RequirePermission('analytics.read')
  overview(@Query() query: AnalyticsQueryDto) { return this.reports.report(query,'overview'); }

  @Get('analytics/minigames') @RequirePermission('analytics.read')
  minigames(@Query() query: AnalyticsQueryDto) { return this.reports.report(query,'minigames'); }

  @Get('integrity/signals') @RequirePermission('integrity.read')
  async risks(@Query() query: RisksQuery) {
    const take = query.limit ?? 50;
    const [id,code] = query.cursor?.split(':') ?? [];
    if (id && !/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(id)) {
      throw new ApiError(400,'INVALID_CURSOR','Invalid integrity cursor.');
    }
    const since = new Date(Date.now()-Math.min(90,query.days ?? 7)*DAY);
    const rows = await this.db.competitiveRiskSignal.findMany({
      where:{createdAt:{gte:since},code:query.code,reviewStatus:query.status,
        ...(id ? {OR:[{runId:{gt:id}},{runId:id,code:{gt:code}}]} : {})},
      orderBy:[{runId:'asc'},{code:'asc'}],take:take+1,
      include:{run:{select:{status:true,playerId:true,issuedAt:true,partition:true}}},
    });
    const items = rows.slice(0,take);
    const last = items.at(-1);
    return {items,next_cursor:rows.length>take&&last ? last.runId+':'+last.code : null};
  }

  @Post('integrity/signals/:id/review') @Mutation('ranked.review')
  review(@Actor() actor: AdminActor,@Param('id',UUID) id:string,@Body() body: RiskDecisionDto) {
    return this.db.$transaction(async tx=>{
      if (body.reason.trim().length<3) throw new ApiError(400,'AUDIT_REASON_REQUIRED','An audit reason is required.');
      const status = body.decision==='CLEAR'?'CLEARED':'CONFIRMED';
      const changed = await tx.competitiveRiskSignal.updateMany({
        where:{runId:id,code:body.code,reviewStatus:'PENDING'},data:{reviewStatus:status,reviewedBy:actor.actorId,reviewedAt:new Date()},
      });
      if (!changed.count) throw new ApiError(409,'SIGNAL_NOT_PENDING','The signal is absent or has already been reviewed.');
      await this.audit.record(actor,{action:'INTEGRITY_SIGNAL_'+status,targetType:'RUN',targetId:id,
        next:{code:body.code,status},reason:body.reason},tx);
      return {run_id:id,code:body.code,status};
    });
  }

  @Get('integrity/reward-activity') @RequirePermission('integrity.read')
  async rewardActivity(@Query() query: DaysQuery) {
    const from = new Date(Date.now()-Math.min(31,query.days ?? 7)*DAY);
    const items = await this.db.$transaction(async tx=>{
      await tx.$executeRaw`SET LOCAL statement_timeout = '5s'`;
      return tx.$queryRaw`
        SELECT "playerId", "createdAt"::date::text utc_day, count(*)::int refused, 'SSV_DAILY_LIMIT' code
        FROM "RewardedAdGrant" WHERE "createdAt">=${utc(from)} AND status='LIMIT_REACHED'
        GROUP BY "playerId","createdAt"::date HAVING count(*)>=3
        ORDER BY utc_day DESC,refused DESC,"playerId" ASC LIMIT 100`;
    });
    return {status:'measured',since:from,threshold:3,items};
  }

  @Get('moderation/reports/:id/evidence/:type/:entityId') @RequirePermission('moderation.read')
  evidence(@Param('id',UUID) id:string,@Param('type') type:string,@Param('entityId',UUID) entityId:string) {
    return this.ops.inspectEvidence(id,type,entityId);
  }

  @Post('moderation/reports/:id/warnings') @Mutation('moderation.warn')
  warn(@Actor() actor:AdminActor,@Param('id',UUID) id:string,@Body() body:ReportWarningDto,@Headers('idempotency-key') key:string) {
    return this.ops.warn(actor,id,body,key);
  }
}
