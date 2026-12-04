/**
 * Internal season operations CLI (admin token not required — uses DATABASE_URL directly).
 *
 * Usage:
 *   node dist/seasons/ops-seasons.js create --number 1 --code season_01 \
 *     --title OS24_SEASON_TITLE_01 --starts 2026-04-01T00:00:00Z
 *   node dist/seasons/ops-seasons.js schedule --id <uuid> --starts ... --ends ...
 *   node dist/seasons/ops-seasons.js activate --id <uuid>
 *   node dist/seasons/ops-seasons.js finalize --id <uuid>
 *   node dist/seasons/ops-seasons.js status --id <uuid>
 *   node dist/seasons/ops-seasons.js archive --id <uuid>
 *   node dist/seasons/ops-seasons.js retry-rewards --id <uuid>
 */
import { PrismaClient } from '@prisma/client';
import { randomUUID } from 'node:crypto';
import { SEASON_DEFAULTS, SEASON_RESET, SEASON_REWARDS } from './season-config';

const db = new PrismaClient();

function arg(name: string): string | undefined {
  const index = process.argv.indexOf(`--${name}`);
  return index >= 0 ? process.argv[index + 1] : undefined;
}

async function main() {
  const cmd = process.argv[2];
  if (!cmd) {
    console.error('Missing command');
    process.exit(1);
  }
  if (cmd === 'create') {
    const number = Number(arg('number') ?? '1');
    const code = arg('code') ?? `season_${String(number).padStart(2, '0')}`;
    const title = arg('title') ?? `OS24_SEASON_TITLE_${String(number).padStart(2, '0')}`;
    const description = arg('description') ?? `OS24_SEASON_DESC_${String(number).padStart(2, '0')}`;
    const starts = arg('starts');
    if (!starts) throw new Error('--starts UTC ISO required');
    const startsAt = new Date(starts);
    const endsAt = arg('ends')
      ? new Date(arg('ends')!)
      : new Date(startsAt.getTime() + SEASON_DEFAULTS.durationDays * 86_400_000);
    const season = await db.competitiveSeason.create({
      data: {
        id: randomUUID(),
        seasonNumber: number,
        code,
        nameKey: title,
        titleKey: title,
        descriptionKey: description,
        themeConfig: { palette: 'neon', accent: 'cyan', art: 'neon_awakening' },
        startsAt,
        endsAt,
        status: 'DRAFT',
        rulesetVersion: 2,
        rewardPolicyVersion: SEASON_REWARDS.version,
        resetConfigVersion: SEASON_RESET.version,
      },
    });
    console.log(JSON.stringify(season, null, 2));
    return;
  }
  const id = arg('id');
  if (!id) throw new Error('--id required');
  if (cmd === 'schedule') {
    const startsAt = arg('starts') ? new Date(arg('starts')!) : undefined;
    const endsAt = arg('ends') ? new Date(arg('ends')!) : undefined;
    const season = await db.competitiveSeason.update({
      where: { id },
      data: {
        ...(startsAt ? { startsAt } : {}),
        ...(endsAt ? { endsAt } : {}),
        status: 'SCHEDULED',
      },
    });
    console.log(JSON.stringify(season, null, 2));
    return;
  }
  if (cmd === 'activate') {
    const others = await db.competitiveSeason.count({
      where: { status: { in: ['ACTIVE', 'FINALIZING'] }, id: { not: id } },
    });
    if (others > 0) throw new Error('Another active season exists');
    const season = await db.competitiveSeason.update({
      where: { id },
      data: { status: 'ACTIVE' },
    });
    console.log(JSON.stringify(season, null, 2));
    return;
  }
  if (cmd === 'finalize') {
    await db.competitiveSeason.update({ where: { id }, data: { status: 'FINALIZING' } });
    console.log(JSON.stringify({ id, status: 'FINALIZING', note: 'API reconcile/processFinalization will complete rewards' }));
    return;
  }
  if (cmd === 'archive') {
    const season = await db.competitiveSeason.update({
      where: { id },
      data: { status: 'ARCHIVED' },
    });
    console.log(JSON.stringify(season, null, 2));
    return;
  }
  if (cmd === 'status') {
    const season = await db.competitiveSeason.findUniqueOrThrow({ where: { id } });
    const participants = await db.seasonPlayerRating.count({
      where: { seasonId: id, verifiedMatches: { gt: 0 } },
    });
    const job = await db.seasonFinalizationJob.findUnique({ where: { seasonId: id } });
    console.log(JSON.stringify({ season, participants, job }, null, 2));
    return;
  }
  if (cmd === 'retry-rewards') {
    const updated = await db.seasonReward.updateMany({
      where: { seasonId: id, status: 'FAILED' },
      data: { status: 'PENDING', failureReason: null },
    });
    console.log(JSON.stringify({ reset_to_pending: updated.count }));
    return;
  }
  throw new Error(`Unknown command ${cmd}`);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
}).finally(async () => {
  await db.$disconnect();
});
