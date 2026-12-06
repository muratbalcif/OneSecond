/**
 * OS-40 notification operations CLI (DATABASE_URL directly; never starts the worker).
 *
 * Usage:
 *   node dist/notifications/ops-notifications.js list
 *   node dist/notifications/ops-notifications.js create --file campaign.json
 *   node dist/notifications/ops-notifications.js preview  --id <uuid>
 *   node dist/notifications/ops-notifications.js test     --id <uuid> --player <admin player uuid>
 *   node dist/notifications/ops-notifications.js schedule --id <uuid>
 *   node dist/notifications/ops-notifications.js activate --id <uuid> --confirm "<exact campaign name>"
 *   node dist/notifications/ops-notifications.js pause    --id <uuid>
 *   node dist/notifications/ops-notifications.js cancel   --id <uuid>
 *   node dist/notifications/ops-notifications.js metrics  [--days 7]
 */
import { readFileSync } from 'node:fs';
import { Module } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import { CommonModule } from '../common/common.module';
import { CampaignService } from './campaign.service';
import { NotificationsModule } from './notifications.module';

process.env.NOTIFICATION_WORKER_ENABLED = 'false';

@Module({ imports: [CommonModule, NotificationsModule] })
class OpsNotificationsModule {}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function arg(name: string): string | undefined {
  const index = process.argv.indexOf(`--${name}`);
  return index >= 0 ? process.argv[index + 1] : undefined;
}

function id(name = 'id'): string {
  const value = arg(name) ?? '';
  if (!UUID.test(value)) throw new Error(`--${name} <uuid> required`);
  return value;
}

async function main() {
  const cmd = process.argv[2];
  if (!cmd) throw new Error('Missing command: list | create | preview | test | schedule | activate | pause | cancel | metrics');
  const app = await NestFactory.createApplicationContext(OpsNotificationsModule, { logger: false });
  try {
    const campaigns = app.get(CampaignService);
    const print = (value: unknown) => console.log(JSON.stringify(value, null, 2));
    switch (cmd) {
      case 'list': return print(await campaigns.list());
      case 'create': {
        const file = arg('file');
        if (!file) throw new Error('--file <campaign.json> required');
        return print(await campaigns.create(JSON.parse(readFileSync(file, 'utf8')), 'cli'));
      }
      case 'preview': return print(await campaigns.preview(id()));
      case 'test': return print(await campaigns.test(id(), id('player')));
      case 'schedule': return print(await campaigns.transition(id(), 'SCHEDULED'));
      case 'activate': return print(await campaigns.transition(id(), 'ACTIVE', arg('confirm')));
      case 'pause': return print(await campaigns.transition(id(), 'PAUSED'));
      case 'cancel': return print(await campaigns.transition(id(), 'CANCELLED'));
      case 'metrics': {
        const days = Math.min(90, Math.max(1, Number(arg('days')) || 7));
        return print(await campaigns.metrics(new Date(Date.now() - days * 86_400_000)));
      }
      default: throw new Error(`Unknown command: ${cmd}`);
    }
  } finally {
    await app.close();
  }
}

void main().catch((error) => {
  console.error(error instanceof Error ? error.message : error);
  process.exitCode = 1;
});
