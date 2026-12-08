import {
  applyDecorators, Body, Controller, Get, Headers, HttpCode, Param, ParseIntPipe, ParseUUIDPipe, Patch, Post, Query, UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { ApiHeader, ApiTags } from '@nestjs/swagger';
import { ApiError } from '../common/http';
import type { CampaignInput } from '../notifications/campaign.service';
import { Actor, RequirePermission, type AdminActor } from './admin-context';
import { AdminAuditService } from './admin-audit.service';
import { AdminCompetitionService } from './admin-competition.service';
import { AdminDashboardService } from './admin-dashboard.service';
import { AdminOpsService } from './admin-ops.service';
import { AdminPlayersService } from './admin-players.service';
import { AdminGuard } from './admin.guard';
import * as D from './admin.dto';
import { AdminIdempotencyInterceptor } from './idempotency.interceptor';
import { LiveConfigService } from './live-config.service';
import { can, permissionsOf, type Permission } from './permissions';

/** Shared by every admin controller: HMAC auth + RBAC guard, idempotent mutations, OpenAPI headers. */
export function Admin(tag: string) {
  return applyDecorators(
    ApiTags(`admin:${tag}`),
    ApiHeader({ name: 'X-Admin-Key-Id', required: true }),
    ApiHeader({ name: 'X-Admin-Timestamp', required: true, description: 'Unix seconds; ±300 s' }),
    ApiHeader({ name: 'X-Admin-Nonce', required: true, description: '16-64 chars [A-Za-z0-9_-], single use' }),
    ApiHeader({ name: 'X-Admin-Actor', required: true, description: 'MZG Studio user id' }),
    ApiHeader({ name: 'X-Admin-Role', required: true }),
    ApiHeader({ name: 'X-Admin-Signature', required: true, description: 'hex HMAC-SHA256 of the RRADMIN1 canonical string' }),
    ApiHeader({ name: 'Idempotency-Key', required: false, description: 'Required on every POST/PATCH (8-96 chars)' }),
    UseGuards(AdminGuard),
    UseInterceptors(AdminIdempotencyInterceptor),
  );
}

export const Mutation = (permission: Permission) => applyDecorators(RequirePermission(permission), HttpCode(200));
export const UUID = new ParseUUIDPipe({ exceptionFactory: () => new ApiError(400, 'INVALID_ID', 'The identifier is invalid.') });

@Controller('admin')
@Admin('core')
export class AdminCoreController {
  constructor(
    private readonly dashboard: AdminDashboardService,
    private readonly audit: AdminAuditService,
  ) {}

  @Get('me/permissions') @RequirePermission('dashboard.read')
  me(@Actor() actor: AdminActor) {
    return { actor_id: actor.actorId, role: actor.role, key_id: actor.keyId, permissions: permissionsOf(actor.role) };
  }

  @Get('dashboard') @RequirePermission('dashboard.read')
  overview(@Query() query: D.RangeQuery) {
    return this.dashboard.overview(this.dashboard.range(query));
  }

  @Get('health') @RequirePermission('dashboard.read')
  health() {
    return this.dashboard.health();
  }

  @Get('audit') @RequirePermission('audit.read')
  auditLog(@Query() query: D.AuditQuery) {
    return this.audit.list(query);
  }
}

@Controller('admin/players')
@Admin('players')
export class AdminPlayersController {
  constructor(private readonly players: AdminPlayersService, private readonly competition: AdminCompetitionService) {}

  @Get() @RequirePermission('players.read')
  search(@Actor() actor: AdminActor, @Query() query: D.PlayerSearchQuery) {
    return this.players.search(actor, query);
  }

  @Get('deletion-requests') @RequirePermission('players.deletion.review')
  deletions(@Query() query: D.PageQuery) {
    return this.players.deletionRequests(query.cursor);
  }

  @Get(':id') @RequirePermission('players.read')
  detail(@Actor() actor: AdminActor, @Param('id', UUID) id: string) {
    return this.players.detail(actor, id);
  }

  @Get(':id/:section') @RequirePermission('players.read')
  section(@Actor() actor: AdminActor, @Param() params: D.PlayerSectionParam) {
    return this.players.section(actor, params.id, params.section);
  }

  @Post(':id/suspend') @Mutation('players.suspend')
  suspend(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.SuspendDto) {
    return this.players.suspend(actor, id, body);
  }

  @Post(':id/unsuspend') @Mutation('players.suspend')
  unsuspend(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.ReasonDto) {
    return this.players.unsuspend(actor, id, body.reason);
  }

  @Post(':id/revoke-sessions') @Mutation('players.sessions.revoke')
  revoke(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.ReasonDto) {
    return this.players.revokeSessions(actor, id, body.reason);
  }

  @Post(':id/wallet-adjustments') @Mutation('economy.grant')
  wallet(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.WalletAdjustDto, @Headers('idempotency-key') key: string) {
    return this.players.adjustWallet(actor, id, body, key);
  }

  @Post(':id/cosmetics/grant') @Mutation('cosmetics.grant')
  grantCosmetic(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.CosmeticGrantDto) {
    return this.players.grantCosmetic(actor, id, body.cosmetic_id, body.reason);
  }

  @Post(':id/cosmetics/revoke') @Mutation('cosmetics.grant')
  revokeCosmetic(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.CosmeticGrantDto) {
    return this.players.revokeCosmetic(actor, id, body.cosmetic_id, body.reason);
  }

  @Post(':id/messages') @Mutation('notifications.send')
  message(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.PlayerMessageDto, @Headers('idempotency-key') key: string) {
    return this.players.notify(actor, id, body, key);
  }

  @Post(':id/notes') @Mutation('players.notes')
  note(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.NoteDto) {
    return this.players.addNote(actor, 'PLAYER', id, body.body);
  }

  @Post(':id/rp-corrections') @Mutation('ranked.correct')
  correctRp(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.RpCorrectionDto, @Headers('idempotency-key') key: string) {
    return this.competition.correctRp(actor, id, body, key);
  }

  @Post(':id/deletion-review') @Mutation('players.deletion.review')
  reviewDeletion(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.DeletionReviewDto) {
    return this.players.reviewDeletion(actor, id, body.decision, body.reason);
  }

}

@Controller('admin/seasons')
@Admin('seasons')
export class AdminSeasonsController {
  constructor(private readonly competition: AdminCompetitionService) {}

  @Get() @RequirePermission('seasons.read')
  list() { return this.competition.listSeasons(); }

  @Get(':id') @RequirePermission('seasons.read')
  get(@Param('id', UUID) id: string) { return this.competition.getSeason(id); }

  @Get(':id/reward-preview') @RequirePermission('seasons.read')
  preview(@Param('id', UUID) id: string) { return this.competition.previewRewards(id); }

  @Get(':id/reward-failures') @RequirePermission('seasons.read')
  failures(@Param('id', UUID) id: string) { return this.competition.rewardFailures(id); }

  @Get(':id/leaderboard') @RequirePermission('ranked.read')
  board(@Param('id', UUID) id: string, @Query() query: D.OffsetQuery) {
    return this.competition.seasonLeaderboard(id, query.limit, query.offset);
  }

  @Post() @Mutation('seasons.write')
  create(@Actor() actor: AdminActor, @Body() body: D.SeasonDraftDto) { return this.competition.createSeason(actor, body); }

  @Patch(':id') @RequirePermission('seasons.write')
  edit(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.SeasonDraftDto) {
    return this.competition.editSeason(actor, id, body);
  }

  @Post(':id/duplicate') @Mutation('seasons.write')
  duplicate(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.SeasonDuplicateDto) {
    return this.competition.duplicateSeason(actor, id, body);
  }

  @Post(':id/schedule') @Mutation('seasons.write')
  schedule(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.SeasonScheduleDto) {
    return this.competition.scheduleSeason(actor, id, body);
  }

  @Post(':id/start') @Mutation('seasons.write')
  start(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.ConfirmDto) {
    return this.competition.startSeason(actor, id, body);
  }

  @Post(':id/cancel') @Mutation('seasons.write')
  cancel(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.ReasonDto) {
    return this.competition.cancelSeason(actor, id, body.reason);
  }

  @Post(':id/finalize') @Mutation('seasons.write')
  finalize(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.ConfirmDto) {
    return this.competition.finalizeSeason(actor, id, body);
  }

  @Post(':id/retry-rewards') @Mutation('seasons.write')
  retryRewards(@Actor() actor: AdminActor, @Param('id', UUID) id: string) { return this.competition.retrySeasonRewards(actor, id); }

  @Post(':id/retry-finalization') @Mutation('seasons.write')
  retryFinalization(@Actor() actor: AdminActor, @Param('id', UUID) id: string) { return this.competition.retryFinalization(actor, id); }

  @Post(':id/archive') @Mutation('seasons.write')
  archive(@Actor() actor: AdminActor, @Param('id', UUID) id: string) { return this.competition.archiveSeason(actor, id); }
}

@Controller('admin')
@Admin('competition')
export class AdminCompetitionController {
  constructor(private readonly competition: AdminCompetitionService) {}

  @Get('ranked') @RequirePermission('ranked.read')
  ranked() { return this.competition.ranked(); }

  @Get('leaderboards/global') @RequirePermission('ranked.read')
  global(@Query() query: D.GlobalBoardQuery) { return this.competition.globalLeaderboard(query.country, query.limit, query.offset); }

  @Post('leaderboards/refresh') @Mutation('ranked.correct')
  refresh(@Actor() actor: AdminActor, @Body() body: D.RefreshBoardsDto) { return this.competition.refreshLeaderboards(actor, body.partitions, body.reason); }

  @Get('runs') @RequirePermission('ranked.read')
  runs(@Query() query: D.RunsQuery) { return this.competition.runs(query); }

  @Get('runs/:id') @RequirePermission('ranked.read')
  run(@Actor() actor: AdminActor, @Param('id', UUID) id: string) { return this.competition.run(id, can(actor.role,'integrity.read')); }

  @Post('runs/:id/review') @Mutation('ranked.review')
  review(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.RunReviewDto) {
    return this.competition.reviewRun(actor, id, body);
  }

  @Post('runs/:id/invalidate') @Mutation('ranked.correct')
  invalidate(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.ReasonDto) {
    return this.competition.invalidateRun(actor, id, body.reason);
  }

  @Get('challenges/daily') @RequirePermission('challenges.read')
  daily(@Query() query: D.LimitQuery) { return this.competition.dailyChallenges(query.limit); }

  @Get('challenges/daily/preview') @RequirePermission('challenges.read')
  dailyPreview(@Query() query: D.DailyPreviewQuery) { return this.competition.previewDaily(query.date); }

  @Get('bots') @RequirePermission('bots.read')
  bots() { return this.competition.botsOverview(); }

  @Get('bots/list') @RequirePermission('bots.read')
  listBots(@Query() query: D.PageQuery) { return this.competition.listBots(query.cursor, query.limit); }

  @Get('bots/:id') @RequirePermission('bots.read')
  bot(@Param('id', UUID) id: string) { return this.competition.bot(id); }

  @Get('minigames/metrics') @RequirePermission('analytics.read')
  minigames(@Query() query: D.RangeQuery) {
    const to = query.to ? new Date(query.to) : new Date();
    const from = query.from ? new Date(query.from) : new Date(to.getTime() - 7 * 86_400_000);
    return this.competition.minigameMetrics(from, to);
  }
}

const WRITE_PERMISSION: Record<string, Permission> = {
  bots: 'liveconfig.bots.write', ai: 'liveconfig.ai.write',
  minigames: 'liveconfig.minigames.write', ads: 'liveconfig.ads.write', flags: 'liveconfig.flags.write',
  notifications: 'liveconfig.notifications.write', templates: 'liveconfig.templates.write',
};

@Controller('admin/config')
@Admin('live-config')
export class AdminLiveConfigController {
  constructor(private readonly live: LiveConfigService, private readonly audit: AdminAuditService) {}

  @Get(':domain') @RequirePermission('liveconfig.read')
  history(@Param('domain') domain: string) { return this.live.history(this.live.domain(domain)); }

  @Get(':domain/:version/preview') @RequirePermission('liveconfig.read')
  preview(@Param('domain') domain: string, @Param('version', ParseIntPipe) version: number) {
    return this.live.preview(this.live.domain(domain), version);
  }

  @Post(':domain/drafts') @Mutation('liveconfig.read')
  async draft(@Actor() actor: AdminActor, @Param('domain') domain: string, @Body() body: D.ConfigDraftDto) {
    const live = this.writable(actor, domain);
    const reason = this.competitionReason(live,body.reason);
    const row = await this.live.createDraft(live, body, actor.actorId);
    await this.audit.record(actor, { action: 'CONFIG_DRAFT_CREATED', targetType: 'CONFIG', targetId: `${live}:v${row.version}`, next: row, reason });
    return row;
  }

  @Post(':domain/:version/publish') @Mutation('liveconfig.read')
  async publish(@Actor() actor: AdminActor, @Param('domain') domain: string, @Param('version', ParseIntPipe) version: number, @Body() body: D.ReasonDto) {
    const live = this.writable(actor, domain);
    const result = await this.live.publish(live, version, actor.actorId);
    await this.audit.record(actor, {
      action: 'CONFIG_PUBLISHED', targetType: 'CONFIG', targetId: `${live}:v${version}`, previous: result.previous, next: result.published, reason: body.reason,
    });
    return result;
  }

  @Post(':domain/rollback') @Mutation('liveconfig.read')
  async rollback(@Actor() actor: AdminActor, @Param('domain') domain: string, @Body() body: D.ConfigRollbackDto) {
    const live = this.writable(actor, domain);
    const result = await this.live.rollback(live, body.to_version, actor.actorId, body.reason);
    await this.audit.record(actor, {
      action: 'CONFIG_ROLLED_BACK', targetType: 'CONFIG', targetId: `${live}:v${result.published.version}`, previous: result.previous, next: result.published, reason: body.reason,
    });
    return result;
  }

  @Post(':domain/:version/discard') @Mutation('liveconfig.read')
  async discard(@Actor() actor: AdminActor, @Param('domain') domain: string, @Param('version', ParseIntPipe) version: number, @Body() body?: D.OptionalReasonDto) {
    const live = this.writable(actor, domain);
    const reason = this.competitionReason(live,body?.reason);
    const row = await this.live.discard(live, version);
    await this.audit.record(actor, { action: 'CONFIG_DRAFT_DISCARDED', targetType: 'CONFIG', targetId: `${live}:v${version}`, next: row, reason });
    return row;
  }

  /** Routes declare liveconfig.read; writing additionally needs the domain's own write permission. */
  private competitionReason(domain: string, reason: string | undefined) {
    if ((domain === 'bots' || domain === 'ai') && (!reason || reason.trim().length < 3)) {
      throw new ApiError(400,'AUDIT_REASON_REQUIRED','An audit reason is required.');
    }
    return reason;
  }

  private writable(actor: AdminActor, domain: string) {
    const live = this.live.domain(domain);
    if (!can(actor.role, WRITE_PERMISSION[live]!)) {
      void this.audit.recordQuietly(actor, { action: 'ACCESS_DENIED', targetType: 'CONFIG', targetId: live, next: { permission: WRITE_PERMISSION[live] }, outcome: 'DENIED' });
      throw new ApiError(403, 'ADMIN_PERMISSION_DENIED', 'The administrative role lacks this permission.');
    }
    return live;
  }
}

@Controller('admin')
@Admin('operations')
export class AdminOpsController {
  constructor(private readonly ops: AdminOpsService, private readonly players: AdminPlayersService) {}

  @Get('economy') @RequirePermission('economy.read')
  economy() { return this.ops.economyConfig(); }

  @Get('economy/transactions') @RequirePermission('economy.read')
  transactions(@Query() query: D.TransactionsQuery) { return this.ops.transactions(query); }

  @Get('economy/cosmetics') @RequirePermission('economy.read')
  cosmetics() { return this.ops.cosmeticCatalog(); }

  @Patch('economy/cosmetics/:id') @RequirePermission('economy.catalog.write')
  updateCosmetic(@Actor() actor: AdminActor, @Param('id') id: string, @Body() body: D.CosmeticUpdateDto) {
    return this.ops.updateCosmetic(actor, id, body);
  }

  @Get('purchases') @RequirePermission('purchases.read')
  purchases(@Query() query: D.PurchasesQuery) { return this.ops.purchases(query); }

  @Get('purchases/reconciliation') @RequirePermission('purchases.read')
  reconciliation() { return this.ops.reconciliation(); }

  @Get('purchases/:id') @RequirePermission('purchases.read')
  purchase(@Param('id', UUID) id: string) { return this.ops.purchase(id); }

  @Get('ads/metrics') @RequirePermission('analytics.read')
  ads(@Query() query: D.RangeQuery) {
    const to = query.to ? new Date(query.to) : new Date();
    const from = query.from ? new Date(query.from) : new Date(to.getTime() - 7 * 86_400_000);
    return this.ops.adMetrics(from, to);
  }

  @Get('ads/transactions') @RequirePermission('ads.read')
  adTransactions(@Query() query: D.AdTransactionsQuery) { return this.ops.adTransactions(query); }

  @Get('ads/ssv-failures') @RequirePermission('ads.read')
  adSsvFailures(@Query() query: D.DaysQuery) { return this.ops.adSsvFailures(query.days ?? 7); }

  @Get('ads/reconciliation') @RequirePermission('ads.read')
  adReconciliation() { return this.ops.adReconciliation(); }

  @Get('ads/compatibility') @RequirePermission('ads.read')
  adCompatibility() { return this.ops.adCompatibility(); }

  @Post('ads/kill-switch') @Mutation('liveconfig.ads.write')
  adKillSwitch(@Actor() actor: AdminActor, @Body() body: D.KillSwitchDto) { return this.ops.adKillSwitch(actor, body); }

  @Get('notifications/worker-runs') @RequirePermission('notifications.read')
  workerRuns(@Query() query: D.LimitQuery) { return this.ops.workerRuns(query.limit ?? 50); }

  @Get('notifications/outbox') @RequirePermission('notifications.read')
  outbox(@Query() query: D.OutboxQuery) { return this.ops.outbox(query); }

  @Post('notifications/outbox/:id/retry') @Mutation('notifications.campaign')
  outboxRetry(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.ReasonDto) {
    return this.ops.outboxRetry(actor, id, body.reason);
  }

  @Get('notifications/settings') @RequirePermission('notifications.read')
  notificationSettings() { return this.ops.notificationSettings(); }

  @Get('notifications/templates') @RequirePermission('notifications.read')
  templates() { return this.ops.templates(); }

  @Post('notifications/kill-switch') @Mutation('notifications.campaign')
  killSwitch(@Actor() actor: AdminActor, @Body() body: D.KillSwitchDto) { return this.ops.killSwitch(actor, body); }

  @Get('notifications/campaigns') @RequirePermission('notifications.read')
  campaigns() { return this.ops.campaignList(); }

  @Get('notifications/campaigns/:id/preview') @RequirePermission('notifications.read')
  campaignPreview(@Actor() actor: AdminActor, @Param('id', UUID) id: string) { return this.ops.campaignPreview(actor, id); }

  @Get('notifications/metrics') @RequirePermission('analytics.read')
  notificationMetrics(@Query() query: D.DaysQuery) { return this.ops.campaignMetrics(query.days ?? 7); }

  @Post('notifications/campaigns') @Mutation('notifications.campaign')
  campaign(@Actor() actor: AdminActor, @Body() body: D.CampaignDto) { return this.ops.campaignCreate(actor, body as CampaignInput); }

  @Post('notifications/campaigns/:id/test') @Mutation('notifications.campaign')
  campaignTest(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.CampaignTestDto) {
    return this.ops.campaignTest(actor, id, body.player_id);
  }

  @Post('notifications/campaigns/:id/status') @Mutation('notifications.campaign')
  campaignStatus(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.CampaignTransitionDto) {
    return this.ops.campaignTransition(actor, id, body.status, body.confirm, body.reason);
  }

  @Get('moderation/reports') @RequirePermission('moderation.read')
  reports(@Query() query: D.ReportsQuery) { return this.ops.reports(query); }

  @Get('moderation/reports/:id') @RequirePermission('moderation.read')
  report(@Param('id', UUID) id: string) { return this.ops.report(id); }

  @Patch('moderation/reports/:id') @RequirePermission('moderation.write')
  updateReport(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.ReportUpdateDto) {
    return this.ops.updateReport(actor, id, body);
  }

  @Post('moderation/reports/:id/notes') @Mutation('moderation.write')
  reportNote(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.ReportNoteDto) {
    return this.players.addNote(actor, 'REPORT', id, body.body, body.reason);
  }

  @Get('moderation/appeals') @RequirePermission('moderation.read')
  appeals(@Query() query: D.AppealsQuery) { return this.ops.appeals(query.status); }

  @Post('moderation/suspensions/:id/appeal') @Mutation('moderation.write')
  recordAppeal(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.AppealRecordDto) {
    return this.ops.recordAppeal(actor, id, body.note, body.reason);
  }

  @Post('moderation/suspensions/:id/appeal-decision') @Mutation('players.suspend')
  decideAppeal(@Actor() actor: AdminActor, @Param('id', UUID) id: string, @Body() body: D.AppealDecisionDto) {
    return this.ops.decideAppeal(actor, id, body);
  }
}
