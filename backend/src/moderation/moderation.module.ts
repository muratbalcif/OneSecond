import {
  Body, Controller, Delete, Get, HttpCode, Module, Param, ParseUUIDPipe, Post, UseGuards,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { IsIn, IsString, MaxLength, ValidateIf } from 'class-validator';
import { AuthGuard, CurrentPlayer, type AuthenticatedPlayer } from '../auth/auth.guard';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';

class ReportInput {
  @IsIn(['INAPPROPRIATE_NAME', 'SUSPECTED_CHEATING', 'UNWANTED_INVITATIONS', 'OTHER'])
  category!: string;

  @ValidateIf((_object, value) => value !== undefined)
  @IsString()
  @MaxLength(500)
  detail?: string;
}

@ApiTags('moderation')
@ApiBearerAuth()
@UseGuards(AuthGuard)
@Controller('players')
class ReportsController {
  constructor(private readonly prisma: PrismaService, private readonly rate: RedisService) {}

  @Post(':id/block')
  @HttpCode(200)
  async block(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id', ParseUUIDPipe) blockedId: string) {
    if (player.id === blockedId) throw new ApiError(400, 'INVALID_REQUEST', 'A player cannot block their own account.');
    const pairs = [{ creatorId: player.id, inviteeId: blockedId }, { creatorId: blockedId, inviteeId: player.id }];
    const requests = [{ senderId: player.id, recipientId: blockedId }, { senderId: blockedId, recipientId: player.id }];
    const lowId = player.id < blockedId ? player.id : blockedId;
    const highId = player.id < blockedId ? blockedId : player.id;
    for (let attempt = 0; attempt < 3; attempt += 1) {
      try {
        await this.prisma.$transaction(async (db) => {
          if (!await db.player.findFirst({ where: { id: blockedId, deletingAt: null }, select: { id: true } })) {
            throw new ApiError(404, 'PLAYER_NOT_FOUND', 'The player was not found.');
          }
          await db.playerBlock.upsert({
            where: { blockerId_blockedId: { blockerId: player.id, blockedId } },
            create: { blockerId: player.id, blockedId }, update: {},
          });
          await db.friendship.deleteMany({ where: { lowId, highId } });
          await db.friendRequest.updateMany({ where: { OR: requests, state: 'PENDING' }, data: { state: 'CANCELLED' } });
          await db.duel.updateMany({
            where: { OR: pairs, state: { in: ['INVITED', 'ACCEPTED', 'IN_PROGRESS'] } }, data: { state: 'CANCELLED' },
          });
        }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
        try {
          await this.rate.client.incr(`os:lb:ver:friends:${player.id}`);
          await this.rate.client.incr(`os:lb:ver:friends:${blockedId}`);
        } catch { /* best-effort friends leaderboard invalidation */ }
        return { blocked: true };
      } catch (error) {
        if (!(error instanceof Prisma.PrismaClientKnownRequestError) || error.code !== 'P2034') throw error;
      }
    }
    throw new ApiError(409, 'CONFLICT', 'The relationship changed. Retry the operation.');
  }

  @Delete(':id/block')
  async unblock(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id', ParseUUIDPipe) blockedId: string) {
    await this.prisma.playerBlock.deleteMany({ where: { blockerId: player.id, blockedId } });
    return { blocked: false };
  }

  @Post(':id/report')
  @HttpCode(202)
  async report(
    @CurrentPlayer() player: AuthenticatedPlayer,
    @Param('id', ParseUUIDPipe) targetId: string,
    @Body() input: ReportInput,
  ) {
    await this.rate.rate('report', player.id, 6);
    if (targetId === player.id || !await this.prisma.player.findFirst({
      where: { id: targetId, deletingAt: null }, select: { id: true },
    })) {
      throw new ApiError(404, 'PLAYER_NOT_FOUND', 'The player was not found.');
    }
    const recent = await this.prisma.playerReport.findFirst({
      where: {
        reporterId: player.id, targetId, category: input.category,
        createdAt: { gt: new Date(Date.now() - 24 * 3600_000) },
      },
      select: { id: true },
    });
    if (recent) return { status: 'submitted', duplicate: true };
    await this.prisma.$transaction([
      this.prisma.playerReport.create({
        data: {
          reporterId: player.id, targetId, category: input.category,
          detail: input.detail, reviewStatus: 'PENDING',
        },
      }),
      this.prisma.auditLog.create({ data: { playerId: player.id, action: 'PLAYER_REPORTED' } }),
    ]);
    return { status: 'submitted' };
  }
}

@ApiTags('moderation')
@ApiBearerAuth()
@UseGuards(AuthGuard)
@Controller('moderation')
class ModerationController {
  constructor(private readonly prisma: PrismaService) {}

  @Get('reports')
  list(@CurrentPlayer() player: AuthenticatedPlayer) {
    this.requireAdmin(player);
    return this.prisma.playerReport.findMany({ take: 100, orderBy: [{ createdAt: 'desc' }, { id: 'asc' }] });
  }

  @Post('players/:id/hide')
  @HttpCode(200)
  async hide(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id', ParseUUIDPipe) targetId: string) {
    this.requireAdmin(player);
    await this.prisma.$transaction(async (db) => {
      const target = await db.playerProfile.updateMany({ where: { playerId: targetId }, data: { publicProfile: false } });
      if (target.count !== 1) throw new ApiError(404, 'PLAYER_NOT_FOUND', 'The player was not found.');
      await db.moderationAction.create({ data: { targetId, operation: 'HIDE_PROFILE' } });
      await db.auditLog.create({ data: { playerId: player.id, action: 'MODERATION_HIDE_PROFILE' } });
    });
    return { status: 'hidden' };
  }

  private requireAdmin(player: AuthenticatedPlayer): void {
    if (!player.admin) throw new ApiError(403, 'FORBIDDEN', 'This operation is forbidden.');
  }
}

@Module({ controllers: [ReportsController, ModerationController] })
export class ModerationModule {}
