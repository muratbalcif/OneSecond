const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { PrismaClient } = require('@prisma/client');
const { PushService } = require('../dist/notifications/push.service');
const { EngagementService } = require('../dist/notifications/engagement.service');
const { InboxService } = require('../dist/notifications/inbox.service');
const { CampaignService } = require('../dist/notifications/campaign.service');
const { MockPushProvider } = require('../dist/notifications/fcm');
const { raiseNotification } = require('../dist/notifications/outbox');

const dbUrl = process.env.OS10_TEST_DATABASE_URL;
const ALL_ON = new Set(['FEATURE_PUSH_NOTIFICATIONS', 'FEATURE_NOTIFICATION_INBOX', 'FEATURE_NOTIFICATION_PREFERENCES',
  'FEATURE_NOTIFICATION_SOCIAL', 'FEATURE_NOTIFICATION_DUELS', 'FEATURE_NOTIFICATION_CHALLENGES', 'FEATURE_NOTIFICATION_REWARDS',
  'FEATURE_NOTIFICATION_SEASONS', 'FEATURE_NOTIFICATION_RETENTION', 'FEATURE_NOTIFICATION_CAMPAIGNS']);

function config(overrides = {}) {
  const flags = overrides.flags ?? ALL_ON;
  return {
    notificationWorkerEnabled: false, notificationWorkerIntervalSeconds: 30, notificationBatchSize: 100,
    notificationMaxRetries: 3, notificationMaxDailyReminders: 2, notificationMaxWeeklyEngagement: 5,
    notificationMinReminderIntervalHours: 6,
    // Quiet window disabled (start === end) so the test does not depend on the wall clock.
    notificationQuietHoursStart: 0, notificationQuietHoursEnd: 0,
    notificationRetentionDays: [2, 5, 10, 30], notificationHistoryRetentionDays: 90, notificationDeliveryLogRetentionDays: 30,
    enabled: (flag) => flags.has(flag),
    require(flag) { if (!flags.has(flag)) throw new Error('FEATURE_DISABLED'); },
    ...overrides,
  };
}

const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
let counter = Math.floor(Math.random() * (32 ** 6 - 2e6));
/** Unique public codes in the OS-XXXXXX format enforced by Player_publicCode_format. */
function nextCode() {
  counter += 1;
  let n = counter;
  let out = '';
  for (let i = 0; i < 6; i += 1) { out = ALPHABET[n % 32] + out; n = Math.floor(n / 32); }
  return `OS-${out}`;
}

async function player(db) {
  const row = await db.player.create({ data: { publicCode: nextCode() } });
  await db.playerSettings.create({ data: { playerId: row.id, values: { push: { quiet_hours_enabled: false } } } });
  return row.id;
}

function services(db, cfg = config(), behaviour, live) {
  const push = new PushService(db, cfg, live);
  const mock = new MockPushProvider(behaviour);
  push.provider = mock;
  const engagement = new EngagementService(db, cfg, push);
  engagement.onModuleInit();
  return { push, mock, engagement, inbox: new InboxService(db), campaigns: new CampaignService(db, cfg, push) };
}

test('OS-40 notifications against PostgreSQL', { skip: !dbUrl }, async (t) => {
  const db = new PrismaClient({ datasourceUrl: dbUrl });
  const created = [];
  const make = async () => { const id = await player(db); created.push(id); return id; };
  t.after(async () => {
    await db.player.deleteMany({ where: { id: { in: created } } });
    await db.notificationCampaign.deleteMany({ where: { name: { startsWith: 'e2e-' } } });
    await db.$disconnect();
  });

  await t.test('account switch, token rotation and logout never leak messages to a previous account', async () => {
    const { push, mock } = services(db);
    const [alice, bob] = [await make(), await make()];
    const install = randomUUID();
    await push.registerDevice(alice, { installation_id: install, platform: 'android', push_token: `tok-a-${install}`, permission: 'granted', timezone: 'Europe/Istanbul', locale: 'tr-TR' });
    // Bob signs in on the same phone: Alice's row loses the token.
    await push.registerDevice(bob, { installation_id: install, platform: 'android', push_token: `tok-a-${install}`, permission: 'granted' });
    const aliceRow = await db.playerDevice.findUnique({ where: { playerId_deviceId: { playerId: alice, deviceId: install } } });
    assert.equal(aliceRow.pushToken, null);
    await db.$transaction((tx) => raiseNotification(tx, alice, 'FRIEND_REQUEST_RECEIVED', `fr:${alice}`, { requester: 'x' }));
    const result = await push.drain(new Date());
    assert.equal(mock.sent.filter((m) => m.tokens.includes(`tok-a-${install}`)).length, 0, 'Alice message never reaches Bob\'s device');
    assert.equal((await db.pushOutbox.findFirst({ where: { playerId: alice } })).lastError, 'NO_DEVICE');
    assert.ok(result.processed >= 1);
    // Rotation: new token replaces the old one, heartbeat without a token keeps it.
    await push.registerDevice(bob, { installation_id: install, platform: 'android', push_token: `tok-b-${install}`, permission: 'granted' });
    await push.registerDevice(bob, { installation_id: install, platform: 'android', permission: 'granted' });
    const bobRow = await db.playerDevice.findUnique({ where: { playerId_deviceId: { playerId: bob, deviceId: install } } });
    assert.equal(bobRow.pushToken, `tok-b-${install}`);
    assert.ok(bobRow.tokenUpdatedAt);
    // Permission denied disables delivery; logout clears the token.
    await push.updateDevice(bob, install, { permission: 'denied' });
    assert.equal((await db.playerDevice.findUnique({ where: { playerId_deviceId: { playerId: bob, deviceId: install } } })).pushEnabled, false);
    await push.unregisterDevice(bob, install);
    assert.equal((await db.playerDevice.findUnique({ where: { playerId_deviceId: { playerId: bob, deviceId: install } } })).pushToken, null);
  });

  await t.test('OS-43E.1: published templates and paused automations apply at dispatch; worker runs are recorded', async () => {
    const published = {
      templates: { version: 3, payload: { overrides: { DUEL_RESULT_READY: { en: 'Result is in!', tr: 'Sonuç geldi!' } } } },
      notifications: { version: 2, payload: { automations: { DUEL_EXPIRING: false } } },
    };
    const live = { current: (domain) => published[domain] ?? { version: 0, payload: {} } };
    const { push, mock } = services(db, config(), undefined, live);
    const p = await make();
    await push.registerDevice(p, { installation_id: `e1-${p}`, platform: 'android', push_token: `e1-${p}`, permission: 'granted', locale: 'tr' });
    await db.$transaction((tx) => raiseNotification(tx, p, 'DUEL_RESULT_READY', `e1_done:${p}`, { duel_id: 'd-e1' }));
    await db.$transaction((tx) => raiseNotification(tx, p, 'DUEL_EXPIRING', `e1_exp:${p}`, { duel_id: 'd-e1' }));
    const before = await db.notificationWorkerRun.count({ where: { workerId: push.workerId } });
    await push.tick(new Date());
    const message = mock.sent.find((m) => m.tokens.includes(`e1-${p}`));
    assert.equal(message.body, 'Sonuç geldi!');
    assert.equal(message.data.destination, 'DUEL_RESULT', 'destination and deep link stay fixed per type');
    assert.equal(mock.sent.filter((m) => m.tokens.includes(`e1-${p}`)).length, 1);
    const paused = await db.pushOutbox.findFirst({ where: { playerId: p, kind: 'DUEL_EXPIRING' } });
    assert.deepEqual([paused.status, paused.lastError], ['SKIPPED', 'AUTOMATION_DISABLED']);
    const runs = await db.notificationWorkerRun.findMany({ where: { workerId: push.workerId } });
    assert.equal(runs.length, before + 1);
    assert.ok(runs[0].processed >= 2 && runs[0].sent >= 1);
    await push.tick(new Date());
    assert.equal(await db.notificationWorkerRun.count({ where: { workerId: push.workerId } }), before + 1, 'idle ticks are not stored');
  });

  await t.test('dispatch renders the player locale, links to the inbox row, cleans invalid tokens', async () => {
    const bad = new Set();
    const { push, mock } = services(db, config(), (token) => (bad.has(token) ? 'UNREGISTERED' : null));
    const p = await make();
    await push.registerDevice(p, { installation_id: `i1-${p}`, platform: 'android', push_token: `good-${p}`, permission: 'granted', locale: 'tr' });
    await push.registerDevice(p, { installation_id: `i2-${p}`, platform: 'ios', push_token: `dead-${p}`, permission: 'granted', locale: 'tr' });
    bad.add(`dead-${p}`);
    await db.$transaction((tx) => raiseNotification(tx, p, 'DUEL_RESULT_READY', `duel_done:${p}`, { duel_id: 'd-1' }));
    await push.drain(new Date());
    const message = mock.sent.find((m) => m.tokens.includes(`good-${p}`));
    assert.equal(message.body, 'Düello sonucun hazır!');
    assert.equal(message.data.destination, 'DUEL_RESULT');
    assert.equal(message.data.entity_id, 'd-1');
    const inbox = await db.socialNotification.findFirst({ where: { playerId: p, kind: 'DUEL_RESULT_READY' } });
    assert.equal(message.data.notification_id, inbox.id);
    assert.equal(message.channel ?? message.category, 'duels');
    assert.equal((await db.pushOutbox.findFirst({ where: { playerId: p } })).status, 'SENT');
    const dead = await db.playerDevice.findUnique({ where: { playerId_deviceId: { playerId: p, deviceId: `i2-${p}` } } });
    assert.equal(dead.pushToken, null, 'UNREGISTERED token removed');
  });

  await t.test('transient FCM errors retry with backoff, then dead-letter', async () => {
    const { push } = services(db, config(), () => 'UNAVAILABLE');
    const p = await make();
    await push.registerDevice(p, { installation_id: `r-${p}`, platform: 'android', push_token: `retry-${p}`, permission: 'granted' });
    await db.$transaction((tx) => raiseNotification(tx, p, 'FRIEND_REQUEST_ACCEPTED', `fa:${p}`, {}));
    for (let i = 0; i < 3; i += 1) {
      await db.pushOutbox.updateMany({ where: { playerId: p, status: 'PENDING' }, data: { availableAt: new Date(Date.now() - 1000) } });
      await push.drain(new Date());
    }
    const row = await db.pushOutbox.findFirst({ where: { playerId: p } });
    assert.equal(row.status, 'DEAD');
    assert.equal(row.attempts, 3);
    assert.equal(row.sentAt, null, 'failed sends release the engagement budget');
  });

  await t.test('concurrent workers enforce the daily engagement cap atomically', async () => {
    const cfg = config({ notificationMinReminderIntervalHours: 0 });
    const a = services(db, cfg);
    const b = services(db, cfg);
    b.push.provider = a.mock;
    const p = await make();
    await a.push.registerDevice(p, { installation_id: `c-${p}`, platform: 'android', push_token: `cap-${p}`, permission: 'granted' });
    for (const type of ['RETENTION_DAY_2', 'SEASON_STARTED', 'WEEKLY_CHALLENGE_AVAILABLE', 'SEASON_ENDING']) {
      await db.$transaction((tx) => raiseNotification(tx, p, type, `cap:${type}:${p}`, {}, { inbox: false }));
    }
    // Workers would also re-check real eligibility (e.g. weekly progress); this test is about the budget only.
    a.push.eligibility = async () => true;
    b.push.eligibility = async () => true;
    await db.playerEngagementState.upsert({ where: { playerId: p }, create: { playerId: p }, update: {} });
    await Promise.all([a.push.drain(new Date()), b.push.drain(new Date())]);
    const rows = await db.pushOutbox.findMany({ where: { playerId: p } });
    assert.equal(rows.filter((r) => r.status === 'SENT').length, 2, rows.map((r) => `${r.kind}:${r.status}:${r.lastError}`).join(','));
    assert.equal(rows.filter((r) => r.lastError === 'DAILY_CAP').length, 2);
  });

  await t.test('quiet-hours deferral holds the row until the window ends (independent of DB session timezone)', async () => {
    const { push, mock } = services(db);
    const p = await make();
    await push.registerDevice(p, { installation_id: `q-${p}`, platform: 'android', push_token: `quiet-${p}`, permission: 'granted' });
    const now = new Date();
    const hhmm = (d) => d.toISOString().slice(11, 16);
    await push.patchPreferences(p, { quiet_hours_enabled: true, quiet_hours_start: hhmm(new Date(now.getTime() - 3_600_000)),
      quiet_hours_end: hhmm(new Date(now.getTime() + 3_600_000)), timezone: 'UTC' });
    await db.$transaction((tx) => raiseNotification(tx, p, 'FRIEND_REQUEST_RECEIVED', `quiet:${p}`, {}));
    await push.drain(now);
    await push.drain(new Date(now.getTime() + 1000));
    const row = await db.pushOutbox.findFirst({ where: { playerId: p } });
    assert.equal(row.status, 'PENDING');
    assert.equal(row.lastError, 'QUIET_HOURS');
    assert.ok(row.availableAt.getTime() > now.getTime() + 50 * 60_000, row.availableAt.toISOString());
    assert.equal(mock.sent.length, 0);
    await push.drain(new Date(now.getTime() + 2 * 3_600_000));
    assert.equal((await db.pushOutbox.findFirst({ where: { playerId: p } })).status, 'SENT');
  });

  await t.test('category flags and preferences are rechecked at dispatch', async () => {
    const { push } = services(db, config({ flags: new Set(['FEATURE_PUSH_NOTIFICATIONS']) }));
    const p = await make();
    await push.registerDevice(p, { installation_id: `f-${p}`, platform: 'android', push_token: `flag-${p}`, permission: 'granted' });
    await db.$transaction((tx) => raiseNotification(tx, p, 'FRIEND_REQUEST_RECEIVED', `ff:${p}`, {}));
    await push.drain(new Date());
    assert.equal((await db.pushOutbox.findFirst({ where: { playerId: p } })).lastError, 'FEATURE_DISABLED');
    const on = services(db);
    await on.push.patchPreferences(p, { social: false });
    await db.$transaction((tx) => raiseNotification(tx, p, 'FRIEND_REQUEST_ACCEPTED', `ff2:${p}`, {}));
    await on.push.drain(new Date());
    assert.equal((await db.pushOutbox.findFirst({ where: { playerId: p, kind: 'FRIEND_REQUEST_ACCEPTED' } })).lastError, 'CATEGORY_DISABLED');
  });

  await t.test('retention: one stage per cycle, return resets the cycle and cancels queued reminders', async () => {
    const { push, engagement } = services(db);
    const p = await make();
    await push.registerDevice(p, { installation_id: `ret-${p}`, platform: 'android', push_token: `ret-${p}`, permission: 'granted' });
    const now = new Date();
    await db.playerEngagementState.update({ where: { playerId: p }, data: { lastActiveAt: new Date(now.getTime() - 3 * 86_400_000) } })
      .catch(() => db.playerEngagementState.create({ data: { playerId: p, lastActiveAt: new Date(now.getTime() - 3 * 86_400_000) } }));
    await engagement.retentionSweep(now);
    await engagement.retentionSweep(now);
    const queued = await db.pushOutbox.findMany({ where: { playerId: p, kind: { startsWith: 'RETENTION_' } } });
    assert.deepEqual(queued.map((r) => r.kind), ['RETENTION_DAY_2']);
    await engagement.recordActivity(p, { kind: 'foreground', timezone: 'Europe/Istanbul' }, new Date(now.getTime() + 1000));
    const state = await db.playerEngagementState.findUnique({ where: { playerId: p } });
    assert.equal(state.retentionStage, 0);
    assert.equal(state.timezone, 'Europe/Istanbul');
    assert.equal((await db.pushOutbox.findFirst({ where: { playerId: p, kind: 'RETENTION_DAY_2' } })).status, 'CANCELLED');
    await assert.rejects(engagement.recordActivity(p, { kind: 'token_refresh' }), /Activity kind/);
  });

  await t.test('inbox: stable cursor pagination, filters, read/opened/delete with ownership', async () => {
    const { inbox } = services(db);
    const [p, other] = [await make(), await make()];
    await db.$transaction(async (tx) => {
      for (let i = 0; i < 23; i += 1) {
        await raiseNotification(tx, p, i % 2 ? 'SEASON_STARTED' : 'FRIEND_REQUEST_RECEIVED', `ib:${i}`, {}, { inbox: true });
      }
    });
    const seen = [];
    let cursor;
    do {
      const page = await inbox.list(p, { limit: 10, cursor, locale: 'tr' });
      seen.push(...page.items.map((i) => i.id));
      cursor = page.next_cursor ?? undefined;
    } while (cursor);
    assert.equal(seen.length, 23);
    assert.equal(new Set(seen).size, 23);
    const seasons = await inbox.list(p, { category: 'seasons', limit: 50 });
    assert.equal(seasons.items.length, 11);
    assert.equal(seasons.items[0].body, 'A new season has started!');
    assert.equal((await inbox.unreadCount(p)).unread, 23);
    await inbox.markOpened(p, seen[0]);
    await inbox.remove(p, seen[1]);
    assert.equal((await inbox.unreadCount(p)).unread, 21);
    await assert.rejects(inbox.markRead(other, seen[2]), /not found/);
    await assert.rejects(inbox.remove(other, seen[2]), /not found/);
    await inbox.markAllRead(p, 'social');
    const readOrRemoved = new Set(seen.slice(0,2));
    assert.equal((await inbox.unreadCount(p)).unread, seasons.items.filter(item=>!readOrRemoved.has(item.id)).length);
  });

  await t.test('campaigns: opt-in audience, confirmation, pause holds queued rows', async () => {
    const { push, campaigns, mock } = services(db);
    const [optIn, optOut] = [await make(), await make()];
    for (const id of [optIn, optOut]) {
      await push.registerDevice(id, { installation_id: `cmp-${id}`, platform: 'android', push_token: `cmp-${id}`, permission: 'granted', locale: 'tr' });
    }
    await push.patchPreferences(optIn, { announcements: true });
    const campaign = await campaigns.create({ name: `e2e-${optIn}`.slice(0, 40), title_en: 'News', body_en: 'Season 2 is here', title_tr: 'Haber', body_tr: 'Sezon 2 geldi', destination: 'SEASON_OVERVIEW' }, 'admin');
    await assert.rejects(campaigns.transition(campaign.id, 'ACTIVE'), /CAMPAIGN_STATE|Cannot move/);
    await campaigns.transition(campaign.id, 'SCHEDULED');
    await assert.rejects(campaigns.transition(campaign.id, 'ACTIVE', 'wrong'), /confirm/);
    await campaigns.transition(campaign.id, 'ACTIVE', campaign.name);
    // Two workers may select the same campaign before either commits the first batch.
    await Promise.all([campaigns.advance(new Date()), campaigns.advance(new Date())]);
    // Advance until the whole audience is queued (other tests' players may exist in the same database).
    for (let i = 0; i < 50 && (await campaigns.get(campaign.id)).status === 'ACTIVE'; i += 1) await campaigns.advance(new Date());
    const rows = await db.pushOutbox.findMany({ where: { campaignId: campaign.id } });
    assert.ok(rows.some((r) => r.playerId === optIn));
    assert.equal((await campaigns.get(campaign.id)).enqueued, rows.length, 'concurrent workers never double-count a batch');
    assert.equal(new Set(rows.map((r) => r.playerId)).size, rows.length, 'one outbox row per campaign and player');
    assert.ok(!rows.some((r) => r.playerId === optOut), 'announcements are opt-in');
    await campaigns.transition(campaign.id, 'CANCELLED');
    await push.drain(new Date());
    assert.equal(mock.sent.filter((m) => m.tokens.includes(`cmp-${optIn}`)).length, 0, 'cancelled campaign never sends');
  });

  await t.test('load: mock provider fan-out for 100 / 1k / 10k players (no real devices)', { skip: process.env.OS40_RUN_LOAD !== '1' }, async () => {
    for (const size of [100, 1000, 10000]) {
      const ids = Array.from({ length: size }, () => randomUUID());
      const stamp = `${size}${Date.now() % 1e5}`;
      await db.player.createMany({ data: ids.map((id) => ({ id, publicCode: nextCode() })) });
      created.push(...ids);
      await db.playerSettings.createMany({ data: ids.map((id) => ({ playerId: id, values: { push: { quiet_hours_enabled: false } } })) });
      await db.playerDevice.createMany({ data: ids.map((id) => ({ playerId: id, deviceId: `load-${id}`, platform: 'android', pushToken: `load-${id}`, pushEnabled: true, permission: 'granted' })) });
      await db.pushOutbox.createMany({ data: ids.map((id) => ({ playerId: id, kind: 'SEASON_REWARD_AVAILABLE', dedupeKey: `load:${stamp}`, category: 'seasons', expiresAt: new Date(Date.now() + 86_400_000) })) });
      const workers = [0, 1, 2, 3].map(() => services(db, config({ notificationBatchSize: 250 })));
      const started = Date.now();
      let sent = 0;
      for (;;) {
        const results = await Promise.all(workers.map((w) => w.push.drain(new Date())));
        const processed = results.reduce((n, r) => n + r.processed, 0);
        sent += results.reduce((n, r) => n + r.sent, 0);
        if (!processed) break;
      }
      const ms = Date.now() - started;
      const messages = workers.reduce((n, w) => n + w.mock.sent.length, 0);
      console.log(`[OS40-LOAD] players=${size} sent=${sent} messages=${messages} ms=${ms} rate=${Math.round(sent / (ms / 1000))}/s workers=4`);
      assert.equal(sent, size);
      assert.equal(messages, size, 'no duplicate dispatch across 4 workers');
    }
  });
});
