import { Body, Controller, Get, HttpCode, Module, Param, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { AdminAuditService } from '../admin/admin-audit.service';
import { AuthGuard, CurrentPlayer, type AuthenticatedPlayer } from '../auth/auth.guard';
import { SupportService, type CreateTicketInput } from './support.service';

/** OS-45 player Support Center API (always on for signed-in players). Every route is scoped to the caller's own tickets. */
@ApiTags('support')
@ApiBearerAuth()
@UseGuards(AuthGuard)
@Controller('support')
class SupportController {
  constructor(private readonly support: SupportService) {}

  @Get('tickets')
  list(@CurrentPlayer() player: AuthenticatedPlayer, @Query('cursor') cursor?: string) {
    return this.support.listForPlayer(player.id, cursor);
  }

  @Post('tickets')
  @HttpCode(201)
  create(@CurrentPlayer() player: AuthenticatedPlayer, @Body() input: CreateTicketInput) {
    return this.support.create(player.id, input ?? {});
  }

  @Get('tickets/:id')
  detail(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.support.playerTicket(player.id, id);
  }

  @Post('tickets/:id/messages')
  @HttpCode(201)
  reply(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string, @Body() input: { body?: unknown; screenshot?: unknown }) {
    return this.support.playerReply(player.id, id, input ?? {});
  }

  @Post('tickets/:id/close')
  @HttpCode(200)
  close(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.support.playerClose(player.id, id);
  }

  @Get('attachments/:id')
  async attachment(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    const row = await this.support.playerAttachment(player.id, id);
    return { id: row.id, mime: row.mime, size: row.size, data_base64: Buffer.from(row.data).toString('base64') };
  }
}

@Module({ controllers: [SupportController], providers: [SupportService, AdminAuditService], exports: [SupportService] })
export class SupportModule {}
