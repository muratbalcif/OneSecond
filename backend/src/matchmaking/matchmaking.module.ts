import { Body, Controller, Get, Module, Param, Post, UseGuards } from '@nestjs/common';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { SocialModule } from '../social/social.module';
import { MatchmakingService } from './matchmaking.service';

/** OS-37 Smart Matchmaking & AI Battle. Contract: OS37_MATCHMAKING_API_CONTRACT.md. */
@Controller('matchmaking')
@UseGuards(AuthGuard)
class MatchmakingController {
  constructor(private readonly matchmaking: MatchmakingService) {}

  @Get('active')
  active(@CurrentPlayer() player: AuthenticatedPlayer) { return this.matchmaking.active(player.id); }

  @Post('tickets')
  enqueue(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: unknown) {
    return this.matchmaking.enqueue(player.id, body);
  }

  @Get('tickets/:id')
  poll(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.matchmaking.poll(player.id, id);
  }

  @Post('tickets/:id/cancel')
  cancel(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.matchmaking.cancel(player.id, id);
  }

  @Post('tickets/:id/keep-searching')
  keepSearching(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.matchmaking.keepSearching(player.id, id);
  }

  @Post('tickets/:id/play-ai')
  playAi(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string, @Body() body: unknown) {
    return this.matchmaking.acceptBot(player.id, id, body);
  }

  @Post('ai-sessions')
  aiSession(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: unknown) {
    return this.matchmaking.createAiSession(player.id, body);
  }

  @Get('ai-stats')
  aiStats(@CurrentPlayer() player: AuthenticatedPlayer) { return this.matchmaking.aiStats(player.id); }

  @Get('sessions/:id')
  session(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.matchmaking.session(player.id, id);
  }

  @Post('sessions/:id/start')
  start(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.matchmaking.start(player.id, id);
  }

  @Post('sessions/:id/leave')
  leave(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.matchmaking.leave(player.id, id);
  }

  @Post('sessions/:id/complete')
  complete(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string, @Body() body: unknown) {
    return this.matchmaking.completeBot(player.id, id, body);
  }
}

@Module({
  imports: [SocialModule],
  controllers: [MatchmakingController],
  providers: [MatchmakingService],
})
export class MatchmakingModule {}
