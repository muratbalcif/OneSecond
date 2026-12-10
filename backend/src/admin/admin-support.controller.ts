import { Body, Controller, Get, Param, Post, Query } from '@nestjs/common';
import { SupportService } from '../support/support.service';
import { Actor, RequirePermission, type AdminActor } from './admin-context';
import { Admin, Mutation } from './admin.controller';

/** OS-45 Support Tickets for the MZG Studio admin. Every mutation is audited inside its transaction. */
@Controller('admin/support')
@Admin('support')
export class AdminSupportController {
  constructor(private readonly support: SupportService) {}

  @Get('summary') @RequirePermission('support.read')
  summary() { return this.support.adminSummary(); }

  @Get('tickets') @RequirePermission('support.read')
  list(@Query() query: Record<string, string>) { return this.support.adminList(query); }

  @Get('tickets/:id') @RequirePermission('support.read')
  detail(@Actor() actor: AdminActor, @Param('id') id: string) { return this.support.adminTicket(actor, id); }

  @Post('tickets/:id/reply') @Mutation('support.reply')
  reply(@Actor() actor: AdminActor, @Param('id') id: string, @Body() body: { body?: unknown; status?: unknown }) {
    return this.support.adminReply(actor, id, body ?? {});
  }

  @Post('tickets/:id/notes') @Mutation('support.reply')
  note(@Actor() actor: AdminActor, @Param('id') id: string, @Body() body: { body?: unknown }) {
    return this.support.adminNote(actor, id, body ?? {});
  }

  @Post('tickets/:id/assign') @Mutation('support.manage')
  assign(@Actor() actor: AdminActor, @Param('id') id: string, @Body() body: { assignee_id?: unknown }) {
    return this.support.adminAssign(actor, id, body ?? {});
  }

  @Post('tickets/:id/priority') @Mutation('support.manage')
  priority(@Actor() actor: AdminActor, @Param('id') id: string, @Body() body: { priority?: unknown }) {
    return this.support.adminPriority(actor, id, body ?? {});
  }

  @Post('tickets/:id/status') @Mutation('support.reply')
  status(@Actor() actor: AdminActor, @Param('id') id: string, @Body() body: { status?: unknown; reason?: unknown }) {
    return this.support.adminStatus(actor, id, body ?? {});
  }

  @Get('attachments/:id') @RequirePermission('support.read')
  async attachment(@Actor() actor: AdminActor, @Param('id') id: string) {
    const row = await this.support.adminAttachment(actor, id);
    return { id: row.id, mime: row.mime, size: row.size, data_base64: Buffer.from(row.data).toString('base64') };
  }
}
