import { PrismaClient } from '@prisma/client';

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
  const db = new PrismaClient();
  try {
    await db.competitiveSeason.upsert({
      where: { id }, create: { id, nameKey: key, startsAt, endsAt }, update: {},
    });
  } finally {
    await db.$disconnect();
  }
}

void seed().catch(() => {
  process.stderr.write('Season seed failed. Check the requested season and database configuration.\n');
  process.exitCode = 1;
});
