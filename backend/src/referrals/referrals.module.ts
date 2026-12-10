import { Body, Controller, Get, HttpCode, Injectable, Module, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Prisma } from '@prisma/client';
import { AuthGuard, CurrentPlayer, type AuthenticatedPlayer } from '../auth/auth.guard';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { INVITEE_REWARD_SC, INVITER_REWARD_SC, MAX_REWARDED_INVITES, normalizeCode, withinRedeemWindow } from './referral.rules';

@Injectable()
export class ReferralsService {
  constructor(private readonly db: PrismaService) {}

  async summary(playerId: string) {
    const [player, redeemed, invites] = await Promise.all([
      this.db.player.findUniqueOrThrow({ where: { id: playerId }, select: { publicCode: true, createdAt: true } }),
      this.db.referralRedemption.findUnique({ where: { inviteeId: playerId } }),
      this.db.referralRedemption.count({ where: { inviterId: playerId } }),
    ]);
    return {
      code: player.publicCode,
      invited: invites,
      earned_sc: Math.min(invites, MAX_REWARDED_INVITES) * INVITER_REWARD_SC,
      inviter_reward_sc: INVITER_REWARD_SC,
      invitee_reward_sc: INVITEE_REWARD_SC,
      redeemed: redeemed != null,
      can_redeem: redeemed == null && withinRedeemWindow(player.createdAt, new Date()),
    };
  }

  async redeem(playerId: string, rawCode: unknown) {
    const code = normalizeCode(rawCode);
    if (!code) throw new ApiError(400, 'INVALID_CODE', 'Invite code is invalid.');
    try {
      return await this.db.$transaction(async (tx) => {
        const invitee = await tx.player.findUniqueOrThrow({ where: { id: playerId }, select: { publicCode: true, createdAt: true } });
        if (invitee.publicCode === code) throw new ApiError(400, 'OWN_CODE', 'You cannot use your own invite code.');
        if (!withinRedeemWindow(invitee.createdAt, new Date())) throw new ApiError(409, 'TOO_LATE', 'Invite codes are for new players only.');
        const inviter = await tx.player.findUnique({ where: { publicCode: code }, select: { id: true, deletingAt: true } });
        if (!inviter || inviter.deletingAt) throw new ApiError(404, 'CODE_NOT_FOUND', 'Invite code was not found.');
        // Two players inviting each other would just mint SC.
        const mutual = await tx.referralRedemption.findUnique({ where: { inviteeId: inviter.id } });
        if (mutual?.inviterId === playerId) throw new ApiError(409, 'MUTUAL_INVITE', 'You cannot invite the player who invited you.');
        await tx.referralRedemption.create({ data: { inviteeId: playerId, inviterId: inviter.id, code } });
        await this.grant(tx, playerId, 'referral:invitee', INVITEE_REWARD_SC, inviter.id);
        const rewarded = await tx.referralRedemption.count({ where: { inviterId: inviter.id } });
        const inviterRewarded = rewarded <= MAX_REWARDED_INVITES;
        if (inviterRewarded) await this.grant(tx, inviter.id, `referral:inviter:${playerId}`, INVITER_REWARD_SC, playerId);
        const wallet = await tx.currencyWallet.findUniqueOrThrow({ where: { playerId } });
        return { status: 'REDEEMED', reward_sc: INVITEE_REWARD_SC, inviter_rewarded: inviterRewarded, wallet_balance: wallet.balance };
      }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
    } catch (error: unknown) {
      if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') {
        throw new ApiError(409, 'ALREADY_REDEEMED', 'An invite code was already used on this account.');
      }
      if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2034') {
        throw new ApiError(409, 'RETRY', 'Please try again.');
      }
      throw error;
    }
  }

  private async grant(tx: Prisma.TransactionClient, playerId: string, id: string, amount: number, sourceId: string) {
    await tx.currencyWallet.upsert({ where: { playerId }, create: { playerId, balance: 0 }, update: {} });
    await tx.currencyTransaction.create({ data: { playerId, id, transactionType: 'EARN', amount, sourceType: 'referral', sourceId,
      synchronizationStatus: 'SERVER_CONFIRMED' } });
    await tx.currencyWallet.update({ where: { playerId }, data: { balance: { increment: amount }, revision: { increment: 1 } } });
  }
}

/** OS-51 invite-a-friend. Codes are the player's public code; rewards are server-granted SC. */
@ApiTags('referrals')
@ApiBearerAuth()
@UseGuards(AuthGuard)
@Controller('referrals')
class ReferralsController {
  constructor(private readonly referrals: ReferralsService) {}

  @Get('me')
  me(@CurrentPlayer() player: AuthenticatedPlayer) { return this.referrals.summary(player.id); }

  @Post('redeem')
  @HttpCode(200)
  redeem(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: { code?: unknown }) {
    return this.referrals.redeem(player.id, body?.code);
  }
}

@Module({ controllers: [ReferralsController], providers: [ReferralsService] })
export class ReferralsModule {}
