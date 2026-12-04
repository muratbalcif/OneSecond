/**
 * BOT-01 operations CLI (uses DATABASE_URL / REDIS_URL directly).
 *
 * Usage:
 *   node dist/bots/ops-bots.js seed
 *   node dist/bots/ops-bots.js summary
 *   node dist/bots/ops-bots.js tick
 *   node dist/bots/ops-bots.js deactivate --id <uuid>
 *   node dist/bots/ops-bots.js activate --id <uuid>
 *   node dist/bots/ops-bots.js skill --id <uuid> --level PROFESSIONAL
 */
import { NestFactory } from '@nestjs/core';
import { Module } from '@nestjs/common';
import { CommonModule } from '../common/common.module';
import { BotsModule } from './bots.module';
import { BotsService } from './bots.service';
import type { BotSkill } from './bot-names';

@Module({ imports: [CommonModule, BotsModule] })
class OpsBotsModule {}

function arg(name: string): string | undefined {
  const index = process.argv.indexOf(`--${name}`);
  return index >= 0 ? process.argv[index + 1] : undefined;
}

async function main() {
  const cmd = process.argv[2];
  if (!cmd) {
    console.error('Missing command: seed | summary | tick | activate | deactivate | skill');
    process.exit(1);
  }
  const app = await NestFactory.createApplicationContext(OpsBotsModule, { logger: false });
  try {
    const bots = app.get(BotsService);
    if (cmd === 'seed') {
      console.log(JSON.stringify(await bots.ensureSeeded(), null, 2));
      return;
    }
    if (cmd === 'summary') {
      console.log(JSON.stringify(await bots.summary(), null, 2));
      return;
    }
    if (cmd === 'tick') {
      await bots.tick();
      console.log(JSON.stringify({ ok: true }, null, 2));
      return;
    }
    const id = arg('id');
    if (!id) throw new Error('--id required');
    if (cmd === 'activate') {
      console.log(JSON.stringify(await bots.setActive(id, true), null, 2));
      return;
    }
    if (cmd === 'deactivate') {
      console.log(JSON.stringify(await bots.setActive(id, false), null, 2));
      return;
    }
    if (cmd === 'skill') {
      const level = (arg('level') ?? '').toUpperCase() as BotSkill;
      if (!['BEGINNER', 'AMATEUR', 'INTERMEDIATE', 'PROFESSIONAL', 'ELITE'].includes(level)) {
        throw new Error('--level must be a valid skill');
      }
      console.log(JSON.stringify(await bots.setSkill(id, level), null, 2));
      return;
    }
    throw new Error(`Unknown command: ${cmd}`);
  } finally {
    await app.close();
  }
}

void main().catch((error) => {
  console.error(error instanceof Error ? error.message : error);
  process.exitCode = 1;
});
