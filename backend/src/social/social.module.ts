import { Body, Controller, Delete, Get, Module, Param, Post, UseGuards } from '@nestjs/common';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { CompetitionModule } from '../competitive-runs/competition.module';
import { SocialService } from './social.service';

@Controller('friends')
@UseGuards(AuthGuard)
class FriendsController {
  constructor(private readonly social: SocialService) {}

  @Get() list(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.friends(player.id);
  }

  @Get('requests/incoming') incoming(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.requests(player.id, true);
  }

  @Get('requests/outgoing') outgoing(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.requests(player.id, false);
  }

  @Post('requests') invite(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: unknown) {
    return this.social.inviteFriend(player.id, body);
  }

  @Post('requests/:id/accept') accept(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.respondFriend(player.id, id, 'ACCEPTED');
  }

  @Post('requests/:id/decline') decline(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.respondFriend(player.id, id, 'DECLINED');
  }

  @Delete('requests/:id') cancel(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.respondFriend(player.id, id, 'CANCELLED');
  }

  @Delete(':id') remove(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.removeFriend(player.id, id);
  }
}

@Controller('duels')
@UseGuards(AuthGuard)
class DuelsController {
  constructor(private readonly social: SocialService) {}

  @Get() list(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.duels(player.id);
  }

  @Post() invite(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: unknown) {
    return this.social.inviteDuel(player.id, body);
  }

  @Get(':id') details(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.duel(player.id, id);
  }

  @Get(':id/result') result(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.duel(player.id, id);
  }

  @Post(':id/accept') accept(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.respondDuel(player.id, id, 'ACCEPTED');
  }

  @Post(':id/decline') decline(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.respondDuel(player.id, id, 'DECLINED');
  }

  @Post(':id/cancel') cancel(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.respondDuel(player.id, id, 'CANCELLED');
  }

  @Post(':id/start') start(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.startDuel(player.id, id);
  }
}

@Module({
  imports: [CompetitionModule],
  controllers: [FriendsController, DuelsController],
  providers: [SocialService],
  exports: [SocialService],
})
export class SocialModule {}
