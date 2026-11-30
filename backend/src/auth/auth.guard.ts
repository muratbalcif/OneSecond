import { createParamDecorator, Injectable, type CanActivate, type ExecutionContext } from '@nestjs/common';
import type { Request } from 'express';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { Config } from '../config/config';
import { FirebaseService } from './firebase.service';

export interface AuthenticatedPlayer {
  id: string;
  firebaseUid: string;
  admin: boolean;
  accountState: 'anonymous' | 'linked';
}

type AuthRequest = Request & { authenticatedPlayer?: AuthenticatedPlayer };

export const CurrentPlayer = createParamDecorator(
  (_: unknown, ctx: ExecutionContext): AuthenticatedPlayer => {
    const player = ctx.switchToHttp().getRequest<AuthRequest>().authenticatedPlayer;
    if (!player) throw new ApiError(401, 'AUTH_REQUIRED', 'Authentication is required.');
    return player;
  },
);

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(
    private readonly firebase: FirebaseService,
    private readonly prisma: PrismaService,
    private readonly rate: RedisService,
    private readonly config: Config,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<AuthRequest>();
    const token = await this.firebase.verify(request.headers.authorization);
    await this.rate.rate('uid', token.uid, this.config.uidRequestsPerMinute);
    const identity = await this.prisma.playerIdentity.findUnique({
      where: { firebaseUid: token.uid },
      select: { playerId: true, player: { select: { deletingAt: true } } },
    });
    if (!identity || identity.player.deletingAt) {
      throw new ApiError(403, 'PLAYER_UNAVAILABLE', 'The online player is unavailable.');
    }
    request.authenticatedPlayer = {
      id: identity.playerId,
      firebaseUid: token.uid,
      admin: token.admin === true,
      accountState: token.firebase.sign_in_provider === 'anonymous' ? 'anonymous' : 'linked',
    };
    return true;
  }
}
