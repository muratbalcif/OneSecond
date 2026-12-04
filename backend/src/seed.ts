import { PrismaClient } from '@prisma/client';
import { SEASON_RESET, SEASON_REWARDS } from './seasons/season-config';

async function seed(): Promise<void> {
  const id = process.env.OS10_SEED_SEASON_ID;
  const key = process.env.OS10_SEED_SEASON_NAME_KEY;
  const start = process.env.OS10_SEED_SEASON_START;
  const end = process.env.OS10_SEED_SEASON_END;
  if (!id || !key || !start || !end) throw new Error('Explicit season seed values are required');
  if (!/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(id)
      || !/^[A-Z0-9_]{1,64}$/.test(key)
      || !start.endsWith('Z') || !end.endsWith('Z')) {
    throw new Error('Invalid season seed values');
  }
  const startsAt = new Date(start);
  const endsAt = new Date(end);
  if (!(startsAt < endsAt)) throw new Error('Invalid season boundaries');
  const number = Number(process.env.OS10_SEED_SEASON_NUMBER ?? '1');
  const code = process.env.OS10_SEED_SEASON_CODE ?? `season_${String(number).padStart(2, '0')}`;
  const db = new PrismaClient();
  try {
    await db.competitiveSeason.upsert({
      where: { id },
      create: {
        id,
        nameKey: key,
        titleKey: key,
        descriptionKey: `${key}_DESC`,
        seasonNumber: number,
        code,
        startsAt,
        endsAt,
        status: 'DRAFT',
        rulesetVersion: 2,
        rewardPolicyVersion: SEASON_REWARDS.version,
        resetConfigVersion: SEASON_RESET.version,
        themeConfig: { palette: 'neon', accent: 'cyan' },
      },
      update: {},
    });
  } finally {
    await db.$disconnect();
  }
}

void seed().catch(() => {
  process.stderr.write('Season seed failed. Check the requested season and database configuration.\n');
  process.exitCode = 1;
});
