const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomBytes, randomUUID } = require('node:crypto');

const dbUrl = process.env.OS10_TEST_DATABASE_URL;
const qaPlayerId = randomUUID();
const SUPER = { id: 'mzg-super', secret: randomBytes(24).toString('hex') };
const VIEWER = { id: 'mzg-viewer', secret: randomBytes(24).toString('hex') };
const SUPPORT = { id: 'mzg-support', secret: randomBytes(24).toString('hex') };

const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
let counter = Math.floor(Math.random() * (32 ** 6 - 2e6));
function nextCode() {
  counter += 1;
  let n = counter;
  let out = '';
  for (let i = 0; i < 6; i += 1) { out = ALPHABET[n % 32] + out; n = Math.floor(n / 32); }
  return `OS-${out}`;
}

test('OS-43A admin API over HTTP against PostgreSQL', { skip: !dbUrl, timeout: 120_000 }, async (t) => {
  Object.assign(process.env, {
    NODE_ENV: 'test', FEATURE_ONLINE_AUTH: 'true', FEATURE_USERNAME_AUTH: 'true', FEATURE_ADMIN_API: 'true',
    FEATURE_SEASONS: 'true', FEATURE_RANKED_PLAY: 'true', FEATURE_PUSH_NOTIFICATIONS: 'true', FEATURE_NOTIFICATION_CAMPAIGNS: 'true',
    FEATURE_ANALYTICS_INGESTION: 'true', FEATURE_SOFT_CURRENCY: 'true', FEATURE_MANAGED_CHALLENGES: 'true', FEATURE_AI_BATTLE: 'true', FEATURE_QUICK_MATCH: 'true', FIREBASE_PROJECT_ID: 'os43-local-test', RATE_LIMIT_ENABLED: 'false',
    COMPETITIVE_TICKET_SIGNING_KEY: randomBytes(32).toString('hex'),
    ADMIN_API_KEYS: [
      `${SUPER.id}:${SUPER.secret}:SUPER_ADMIN|GAME_ADMIN`,
      `${VIEWER.id}:${VIEWER.secret}:ANALYTICS_VIEWER`,
      `${SUPPORT.id}:${SUPPORT.secret}:PLAYER_SUPPORT|MARKETING_MANAGER`,
    ].join(','),
    ADMIN_LARGE_GRANT_SC: '5000', ADMIN_MAX_GRANT_SC: '100000', ADMIN_TEST_PLAYER_IDS: qaPlayerId,
    NOTIFICATION_WORKER_ENABLED: 'false', FEATURE_BOT_PLAYERS:'true', FEATURE_BOT_LEADERBOARDS:'true',
    FEATURE_BOT_AUTO_REDUCTION:'true', BOT_PLAYER_COUNT:'0',
  });
  const { sign } = require('../dist/admin/admin-auth');
  const { hashPassword } = require('../dist/auth/password');
  const { LEAGUES } = require('../dist/ranked/leagues');
  const { createApi } = require('../dist/main');
  const app = await createApi();
  await app.listen(0, '127.0.0.1');
  const base = await app.getUrl();
  const { PrismaClient } = require('@prisma/client');
  const db = new PrismaClient({ datasourceUrl: dbUrl });

  /** Builds a signed request; returned so a test can replay it byte for byte. */
  function prepare(key, role, method, route, body, options = {}) {
    const raw = body === undefined ? '' : JSON.stringify(body);
    const path = `/api/v1/admin${route}`;
    const timestamp = options.timestamp ?? String(Math.floor(Date.now() / 1000));
    const nonce = randomBytes(12).toString('base64url');
    const actorId = options.actor ?? `studio-${key.id}`;
    const signature = sign(options.secret ?? key.secret, { timestamp, nonce, method, path, body: options.signedBody ?? raw, actorId, role });
    const headers = {
      'X-Admin-Key-Id': key.id, 'X-Admin-Timestamp': timestamp, 'X-Admin-Nonce': nonce, 'X-Admin-Actor': actorId,
      'X-Admin-Role': role, 'X-Admin-Signature': signature,
    };
    if (raw) headers['content-type'] = 'application/json';
    if (method !== 'GET' && options.idem !== null) headers['Idempotency-Key'] = options.idem ?? randomUUID();
    return { url: base + path, init: { method, headers, ...(raw ? { body: raw } : {}) } };
  }
  async function send({ url, init }) {
    const res = await fetch(url, init);
    const text = await res.text();
    return { status: res.status, body: text ? JSON.parse(text) : null, headers: res.headers };
  }
  const call = (key, role, method, route, body, options) => send(prepare(key, role, method, route, body, options));
  const su = (method, route, body, options) => call(SUPER, 'SUPER_ADMIN', method, route, body, options);

  async function player(extra = {}) {
    return (await db.player.create({ data: { publicCode: nextCode(), ...extra } })).id;
  }

  try {
    await t.test('HMAC authentication, replay and clock skew', async () => {
      const ok = await su('GET', '/me/permissions');
      assert.equal(ok.status, 200);
      assert.equal(ok.body.role, 'SUPER_ADMIN');
      assert.ok(ok.body.permissions.includes('audit.read'));

      const unsigned = await fetch(`${base}/api/v1/admin/me/permissions`);
      assert.equal(unsigned.status, 401);
      assert.equal((await call(SUPER, 'SUPER_ADMIN', 'GET', '/me/permissions', undefined, { secret: 'w'.repeat(48) })).body.error.code, 'ADMIN_SIGNATURE_INVALID');
      assert.equal((await call({ id: 'mzg-ghost', secret: SUPER.secret }, 'SUPER_ADMIN', 'GET', '/me/permissions')).status, 401);
      const stale = await call(SUPER, 'SUPER_ADMIN', 'GET', '/me/permissions', undefined, { timestamp: String(Math.floor(Date.now() / 1000) - 600) });
      assert.equal(stale.body.error.code, 'ADMIN_TIMESTAMP_INVALID');
      // Body tampering: signature over one body, another one sent.
      const tampered = await su('POST', `/players/${randomUUID()}/notes`, { body: 'a' }, { signedBody: '{"body":"b"}' });
      assert.equal(tampered.status, 401);

      const request = prepare(SUPER, 'SUPER_ADMIN', 'GET', '/health');
      assert.equal((await send(request)).status, 200);
      const replay = await send(request);
      assert.equal(replay.status, 401);
      assert.equal(replay.body.error.code, 'ADMIN_REPLAY');

      const role = await call(VIEWER, 'SUPER_ADMIN', 'GET', '/me/permissions');
      assert.equal(role.status, 403);
      assert.equal(role.body.error.code, 'ADMIN_ROLE_NOT_ALLOWED');
    });

    await t.test('RBAC denies and audits; analytics viewer is read-only', async () => {
      const target = await player();
      const denied = await call(VIEWER, 'ANALYTICS_VIEWER', 'POST', `/players/${target}/wallet-adjustments`, { amount: 10, kind: 'GRANT', reason: 'should fail' });
      assert.equal(denied.status, 403);
      assert.equal(denied.body.error.code, 'ADMIN_PERMISSION_DENIED');
      const audit = await db.adminAuditLog.findFirst({ where: { actorId: `studio-${VIEWER.id}`, outcome: 'DENIED' }, orderBy: { createdAt: 'desc' } });
      assert.ok(audit, 'denial is audited');
      assert.equal((await call(VIEWER, 'ANALYTICS_VIEWER', 'GET', '/dashboard')).status, 200);
      assert.equal((await call(VIEWER, 'ANALYTICS_VIEWER', 'GET', '/audit')).status, 403);
      const flags = await call(SUPER, 'GAME_ADMIN', 'POST', '/config/flags/drafts', { payload: { disabled: [] } });
      assert.equal(flags.status, 403, 'GAME_ADMIN cannot write flags');
    });

    await t.test('dashboard labels every metric', async () => {
      const res = await su('GET', '/dashboard?tz=Europe/Istanbul');
      assert.equal(res.status, 200);
      const statuses = JSON.stringify(res.body).match(/"status":"(measured|estimated|unavailable)"/g) ?? [];
      assert.ok(statuses.length > 5);
      assert.equal((await su('GET', '/dashboard?tz=Not/AZone')).status, 400);
      assert.equal((await su('GET', '/dashboard?from=2020-01-01&to=2026-01-01')).status, 400, 'range capped');

      const ledgerOwner = await player();
      const ledgerStart = new Date(Date.now() - 86_400_000);
      const ledgerEnd = new Date(ledgerStart.getTime() + 120_000);
      await db.currencyTransaction.createMany({ data: [
        { id: 'audit-earn', playerId: ledgerOwner, transactionType: 'EARN', amount: 70,
          sourceType: 'AUDIT_EARN', sourceId: 'fixture', createdAt: ledgerStart },
        { id: 'audit-spend', playerId: ledgerOwner, transactionType: 'SPEND', amount: 13,
          sourceType: 'AUDIT_SPEND', sourceId: 'fixture', createdAt: new Date(ledgerStart.getTime() + 60_000) },
      ] });
      const range = '?from=' + encodeURIComponent(ledgerStart.toISOString()) + '&to=' + encodeURIComponent(ledgerEnd.toISOString());
      const dashboard = await su('GET', '/dashboard' + range + '&tz=Europe/Istanbul');
      assert.equal(dashboard.status, 200);
      assert.equal(dashboard.body.economy.sc_issued.value, 70);
      assert.equal(dashboard.body.economy.sc_spent.value, 13);
      const analytics = await su('GET', '/analytics/overview' + range);
      assert.equal(analytics.status, 200);
      const economy = analytics.body.server_verified.economy.value;
      assert.equal(economy.find(row => row.source === 'AUDIT_EARN').sc, 70);
      assert.equal(economy.find(row => row.source === 'AUDIT_SPEND').sc, 13);
    });

    await t.test('committed wallet grants remain reserved if storing the idempotent response fails', async () => {
      const target = await player();
      const idem = 'audit-failed-finalize';
      const route = `/players/${target}/wallet-adjustments`;
      const body = { amount: 33, kind: 'GRANT', reason: 'isolated response persistence failure' };
      await db.$executeRawUnsafe(`CREATE FUNCTION audit_fail_idempotent_response() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
          IF NEW."idempotencyKey" = 'audit-failed-finalize' THEN RAISE EXCEPTION 'fixture storage failure'; END IF;
          RETURN NEW;
        END $$`);
      await db.$executeRawUnsafe(`CREATE TRIGGER audit_fail_idempotent_response BEFORE UPDATE ON "AdminIdempotencyKey"
        FOR EACH ROW EXECUTE FUNCTION audit_fail_idempotent_response()`);
      try {
        const failed = await su('POST', route, body, { idem });
        assert.equal(failed.status, 500);
      } finally {
        await db.$executeRawUnsafe('DROP TRIGGER audit_fail_idempotent_response ON "AdminIdempotencyKey"');
        await db.$executeRawUnsafe('DROP FUNCTION audit_fail_idempotent_response()');
      }
      const retried = await su('POST', route, body, { idem });
      assert.equal(retried.status, 409);
      assert.equal(retried.body.error.code, 'IDEMPOTENCY_IN_PROGRESS');
      const wallet = await db.currencyWallet.findUniqueOrThrow({ where: { playerId: target } });
      assert.equal(wallet.balance, 33);
      assert.equal(await db.currencyTransaction.count({ where: { playerId: target } }), 1);
    });

    await t.test('wallet: idempotent grants, concurrent corrections never go negative', async () => {
      const target = await player();
      const idem = randomUUID();
      const first = await su('POST', `/players/${target}/wallet-adjustments`, { amount: 100, kind: 'GRANT', reason: 'support refund' }, { idem });
      assert.equal(first.status, 200);
      assert.equal(first.body.balance, 100);
      const again = await su('POST', `/players/${target}/wallet-adjustments`, { amount: 100, kind: 'GRANT', reason: 'support refund' }, { idem });
      assert.equal(again.headers.get('idempotent-replay'), 'true');
      assert.equal(again.body.balance, 100);
      const reused = await su('POST', `/players/${target}/wallet-adjustments`, { amount: 5, kind: 'GRANT', reason: 'different body' }, { idem });
      assert.equal(reused.status, 422);
      assert.equal((await su('POST', `/players/${target}/wallet-adjustments`, { amount: 1, kind: 'GRANT', reason: 'no key' }, { idem: null })).status, 400);

      const results = await Promise.all(Array.from({ length: 5 }, () =>
        su('POST', `/players/${target}/wallet-adjustments`, { amount: -30, kind: 'CORRECTION', reason: 'duplicate grant' })));
      assert.equal(results.filter((r) => r.status === 200).length, 3);
      assert.ok(results.filter((r) => r.status !== 200).every((r) => r.body.error.code === 'INSUFFICIENT_BALANCE'));
      const wallet = await db.currencyWallet.findUnique({ where: { playerId: target } });
      assert.equal(wallet.balance, 10);
      const ledger = await db.currencyTransaction.count({ where: { playerId: target } });
      assert.equal(ledger, 4);

      const large = await call(SUPPORT, 'PLAYER_SUPPORT', 'POST', `/players/${target}/wallet-adjustments`, { amount: 6000, kind: 'GRANT', reason: 'too large' });
      assert.equal(large.status, 403);
      const correction = await call(SUPPORT, 'PLAYER_SUPPORT', 'POST', `/players/${target}/wallet-adjustments`, { amount: -1, kind: 'CORRECTION', reason: 'not allowed' });
      assert.equal(correction.status, 403);
    });

    await t.test('suspension blocks login without leaking it to wrong passwords', async () => {
      const id = await player({
        identity: { create: { firebaseUid: `os43-${randomUUID()}` } },
        credential: { create: { username: 'os43suspend', normalizedUsername: 'os43suspend', passwordHash: await hashPassword('correct-horse'), recoveryCodeHash: 'x' } },
      });
      const ends = new Date(Date.now() + 86_400_000).toISOString();
      const suspended = await call(SUPPORT, 'PLAYER_SUPPORT', 'POST', `/players/${id}/suspend`, { kind: 'TEMPORARY', ends_at: ends, reason: 'abuse report' });
      assert.equal(suspended.status, 200);
      assert.equal((await call(SUPPORT, 'PLAYER_SUPPORT', 'POST', `/players/${id}/suspend`, { kind: 'PERMANENT', reason: 'x'.repeat(5) })).status, 403);
      const login = (password) => fetch(`${base}/api/v1/auth/login`, {
        method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ username: 'os43suspend', password }),
      }).then(async (r) => ({ status: r.status, body: await r.json() }));
      const blocked = await login('correct-horse');
      assert.equal(blocked.status, 403);
      assert.equal(blocked.body.error.code, 'PLAYER_SUSPENDED');
      assert.notEqual((await login('wrong-password')).body.error.code, 'PLAYER_SUSPENDED');
      const credential = await db.playerCredential.findUnique({ where: { playerId: id } });
      assert.equal(credential.tokenVersion, 1, 'sessions revoked');
      assert.equal((await call(SUPPORT, 'PLAYER_SUPPORT', 'POST', `/players/${id}/unsuspend`, { reason: 'appeal accepted' })).status, 200);
      assert.notEqual((await login('correct-horse')).body.error?.code, 'PLAYER_SUSPENDED');
      const guest = await player();
      assert.equal((await su('POST', `/players/${guest}/revoke-sessions`, { reason: 'lost phone' })).body.error.code, 'REVOKE_UNSUPPORTED_GUEST');
    });

    await t.test('player search and detail sections', async () => {
      const id = await player();
      const code = (await db.player.findUnique({ where: { id } })).publicCode;
      const found = await call(SUPPORT, 'PLAYER_SUPPORT', 'GET', `/players?q=${code}`);
      assert.equal(found.status, 200);
      assert.equal(found.body.items[0].id, id);
      const row = found.body.items[0];
      assert.equal(typeof row.level, 'number');
      assert.equal(typeof row.total_xp, 'number');
      assert.equal(typeof row.sc_balance, 'number');
      assert.equal((await su('GET', `/players?q=${code}&account=registered`)).body.items.length, 0, 'guest is not registered');
      assert.equal((await su('GET', `/players?q=${code}&account=guest`)).body.items[0].id, id);
      assert.equal((await su('GET', '/players?account=bot')).status, 400);
      const asc = (await su('GET', '/players?sort=created_asc&limit=5')).body.items.map((item) => item.created_at);
      assert.deepEqual(asc, [...asc].sort());
      assert.equal((await su('GET', '/players?sort=rating')).status, 400);
      assert.equal((await su('GET', `/players/${id}`)).status, 200);
      for (const section of ['wallet', 'ranked', 'moderation', 'devices']) {
        assert.equal((await su('GET', `/players/${id}/${section}`)).status, 200, section);
      }
      assert.equal((await su('GET', `/players/${id}/passwords`)).status, 400);
      assert.equal((await su('GET', '/players/not-a-uuid')).status, 400);
    });

    await t.test('season lifecycle: confirmation, exceptional start, no duplicate rewards', async () => {
      const rewards = Object.fromEntries(LEAGUES.map((league) => [league.id, { sc: 25, cosmetics: [] }]));
      const startsAt = new Date(Date.now() + 3_600_000).toISOString();
      const endsAt = new Date(Date.now() + 14 * 86_400_000).toISOString();
      const created = await su('POST', '/seasons', { season_number: 943, code: 'S943', starts_at: startsAt, ends_at: endsAt, rules: { min_verified_matches: 1, rewards } });
      assert.equal(created.status, 200, JSON.stringify(created.body));
      const id = created.body.id;
      assert.equal((await su('POST', '/seasons', { season_number: 944, starts_at: startsAt, rules: { reset_factor: 4 } })).status, 422);
      assert.equal((await su('PATCH', `/seasons/${id}`, { names: { en: { title: 'Neon' }, tr: { title: 'Neon TR' } } })).status, 200);
      assert.equal((await su('POST', `/seasons/${id}/schedule`, {})).status, 200);
      const early = await call(SUPER, 'GAME_ADMIN', 'POST', `/seasons/${id}/start`, { confirm: 'S943', reason: 'launch' });
      assert.equal(early.status, 403, 'early start is exceptional');
      assert.equal((await su('POST', `/seasons/${id}/start`, { confirm: 'WRONG', reason: 'launch' })).status, 400);
      const started = await su('POST', `/seasons/${id}/start`, { confirm: 'S943', reason: 'launch' });
      assert.equal(started.status, 200, JSON.stringify(started.body));
      assert.equal((await su('PATCH', `/seasons/${id}`, { title_key: 'OS43_X' })).body.error.code, 'SEASON_FROZEN');

      const a = await player();
      const b = await player();
      await db.seasonPlayerRating.createMany({ data: [
        { seasonId: id, playerId: a, currentRating: 1200, highestRating: 1200, verifiedMatches: 3 },
        { seasonId: id, playerId: b, currentRating: 100, highestRating: 100, verifiedMatches: 0 },
      ] });
      const preview = await su('GET', `/seasons/${id}/reward-preview`);
      assert.equal(preview.body.sc_total, 25);
      const finalized = await su('POST', `/seasons/${id}/finalize`, { confirm: 'S943', reason: 'end' });
      assert.equal(finalized.status, 200, JSON.stringify(finalized.body));
      await su('POST', `/seasons/${id}/finalize`, { confirm: 'S943', reason: 'end again' });
      await su('POST', `/seasons/${id}/retry-rewards`);
      assert.equal(await db.seasonReward.count({ where: { seasonId: id } }), 1, 'one reward, granted once');
      assert.equal((await su('POST', `/seasons/${id}/cancel`, { reason: 'too late' })).status, 409);
      await db.competitiveSeason.update({ where: { id }, data: { status: 'ARCHIVED' } });
    });

    await t.test('ranked: run invalidation is idempotent, RP correction bounded', async () => {
      const id = await player();
      const run = await db.competitiveRun.create({ data: { playerId: id, partition: 'os43-test', config: {}, seed: 's', expiresAt: new Date(Date.now() + 60_000), status: 'ACCEPTED' } });
      await db.competitiveScore.create({ data: { runId: run.id, playerId: id, partition: 'os43-test', score: 900 } });
      const corrections = await Promise.all([1,2].map(()=>su('POST', `/runs/${run.id}/invalidate`, { reason: 'cheat confirmed' })));
      assert.ok(corrections.every(result=>result.status===200));
      assert.deepEqual(corrections.map(result=>result.body.duplicate).sort(),[false,true]);
      assert.equal(await db.competitiveScore.count({ where: { runId: run.id } }), 0);
      assert.equal((await su('POST', `/players/${id}/rp-corrections`, { delta: 9000, reason: 'too big' })).status, 400);
      const idem = randomUUID();
      const rpPath = `/players/${id}/rp-corrections`;
      const body = {delta:25,reason:'Verified fixture correction'};
      const rp = await su('POST',rpPath,body,{idem});
      assert.equal(rp.status,200,JSON.stringify(rp.body));
      await db.adminIdempotencyKey.deleteMany({where:{idempotencyKey:idem}});
      assert.equal((await su('POST',rpPath,body,{idem})).body.id,rp.body.id);
      await db.adminIdempotencyKey.deleteMany({where:{idempotencyKey:idem}});
      assert.equal((await su('POST',rpPath,{...body,delta:30},{idem})).status,422);
    });

    await t.test('live config: validate, publish, rollback, kill switch', async () => {
      const bad = await su('POST', '/config/ads/drafts', { payload: { interstitial_min_interval_seconds: 5 } });
      assert.equal(bad.status, 200);
      const badPreview = await su('GET', `/config/ads/${bad.body.version}/preview`);
      assert.equal(badPreview.body.valid, false);
      assert.equal((await su('POST', `/config/ads/${bad.body.version}/publish`, { reason: 'try' })).status, 422);

      const good = await call(SUPPORT, 'MARKETING_MANAGER', 'POST', '/config/ads/drafts', { payload: { interstitial_min_interval_seconds: 300 } });
      assert.equal(good.status, 200);
      const published = await call(SUPPORT, 'MARKETING_MANAGER', 'POST', `/config/ads/${good.body.version}/publish`, { reason: 'calmer ads' });
      assert.equal(published.status, 200);
      const stale = await su('POST', '/config/ads/drafts', { payload: { banner_enabled: true } });
      const v2 = await su('POST', '/config/ads/drafts', { payload: { interstitial_min_interval_seconds: 600 } });
      await su('POST', `/config/ads/${v2.body.version}/publish`, { reason: 'even calmer' });
      const staleDenied = await su('POST', `/config/ads/${stale.body.version}/publish`, { reason: 'stale draft' });
      assert.equal(staleDenied.body.error.code, 'CONFIG_STALE_DRAFT');
      const rolled = await su('POST', '/config/ads/rollback', { to_version: good.body.version, reason: 'revert' });
      assert.equal(rolled.status, 200);
      const history = await su('GET', '/config/ads');
      assert.equal(history.body.current_version, rolled.body.published.version);
      assert.deepEqual(history.body.items.find((v) => v.version === rolled.body.published.version).payload, { interstitial_min_interval_seconds: 300 });
      const pub = await (await fetch(`${base}/api/v1/config`)).json();
      assert.equal(pub.live.ads.payload.interstitial_min_interval_seconds, 300);

      const on = await su('POST', '/notifications/kill-switch', { active: true, reason: 'bad campaign' });
      assert.equal(on.status, 200);
      const off = await (await fetch(`${base}/api/v1/config`)).json();
      assert.equal(off.features.FEATURE_PUSH_NOTIFICATIONS, false);
      assert.equal(off.features.FEATURE_NOTIFICATION_CAMPAIGNS, false);
      await su('POST', '/notifications/kill-switch', { active: false, reason: 'resolved' });
      const back = await (await fetch(`${base}/api/v1/config`)).json();
      assert.equal(back.features.FEATURE_PUSH_NOTIFICATIONS, true);
      const deployOnly = await su('POST', '/config/flags/drafts', { payload: { disabled: ['FEATURE_ADMIN_API'] } });
      assert.equal((await su('GET', `/config/flags/${deployOnly.body.version}/preview`)).body.valid, false);
    });

    await t.test('mini-games: admin publish reaches the public config, merged catalog and client sync', async () => {
      const before = await su('GET', '/config/minigames');
      assert.equal(before.status, 200);
      assert.equal(before.body.catalog.length, require('../dist/admin/live-config').MINIGAME_IDS.length);
      assert.deepEqual(before.body.catalog.filter((g) => g.id === 'odd_word').map((g) => [g.family, g.mechanic]), [['language', 'group_words']]);
      assert.equal(before.body.catalog.find((g) => g.id === 'tap_target').name.tr, 'Hedefe Dokun');
      const payload = { games: { quick_math: { enabled: false }, tap_target: { weight: 60, min_difficulty: 2, round_durations_ms: [1000, 2000] } } };
      const draft = await call(SUPER, 'GAME_ADMIN', 'POST', '/config/minigames/drafts', { payload, note: 'e2e mini-game flow' });
      assert.equal(draft.status, 200, JSON.stringify(draft.body));
      const preview = await su('GET', `/config/minigames/${draft.body.version}/preview`);
      assert.equal(preview.body.valid, true, JSON.stringify(preview.body));
      assert.equal((await call(SUPER, 'GAME_ADMIN', 'POST', `/config/minigames/${draft.body.version}/publish`, { reason: 'e2e publish' })).status, 200);
      const history = await su('GET', '/config/minigames');
      const math = history.body.catalog.find((g) => g.id === 'quick_math');
      const tap = history.body.catalog.find((g) => g.id === 'tap_target');
      assert.deepEqual([math.enabled, math.overridden, tap.weight, tap.min_difficulty, tap.round_durations_ms], [false, true, 60, 2, [1000, 2000]]);
      const pub = await (await fetch(`${base}/api/v1/config`)).json();
      assert.equal(pub.live.minigames.version, draft.body.version);
      assert.deepEqual(pub.live.minigames.payload, payload);
      // Hand the exact public document to the Godot test (tests/os43_minigame_sync.gd) when asked.
      if (process.env.OS43_MINIGAMES_FIXTURE) require('node:fs').writeFileSync(process.env.OS43_MINIGAMES_FIXTURE, JSON.stringify(pub));
      // A client reports the version it applied on game_start; Studio sees it, older clients stay unreported.
      const { AnalyticsService } = require('../dist/analytics/analytics.service');
      const analytics = app.get(AnalyticsService);
      const reporter = await player();
      const legacy = await player();
      const start = (extra) => ({ id: randomUUID(), type: 'game_start', at: new Date().toISOString(), platform: 'android', locale: 'tr', app_version: '1.4.0', mode: 'classic', ...extra });
      await analytics.ingest(reporter, { version: 1, events: [start({ config_version: draft.body.version })] });
      await analytics.ingest(legacy, { version: 1, events: [start({ app_version: '1.3.0' })] });
      const sync = (await su('GET', '/config/minigames')).body.client_sync;
      assert.deepEqual(sync.applied_versions.map((row) => [row.version, row.players]), [[draft.body.version, 1]]);
      assert.ok(sync.last_sync_at);
      const apps = Object.fromEntries(sync.app_versions.map((row) => [row.app_version, [row.players, row.reporting]]));
      assert.deepEqual([apps['1.4.0'], apps['1.3.0']], [[1, 1], [1, 0]]);
      const reset = await su('POST', '/config/minigames/drafts', { payload: { games: {} }, note: 'e2e restore' });
      assert.equal((await su('POST', `/config/minigames/${reset.body.version}/publish`, { reason: 'e2e restore' })).status, 200);
    });

    await t.test('campaign test sends only reach configured QA players', async () => {
      const created = await call(SUPPORT, 'MARKETING_MANAGER', 'POST', '/notifications/campaigns', {
        name: 'os43-e2e', title_en: 'Hi', body_en: 'Hello', title_tr: 'Selam', body_tr: 'Merhaba',
      });
      assert.equal(created.status, 200, JSON.stringify(created.body));
      const test = await call(SUPPORT, 'MARKETING_MANAGER', 'POST', `/notifications/campaigns/${created.body.id}/test`, { player_id: randomUUID() });
      assert.equal(test.body.error.code, 'NOT_A_TEST_PLAYER');
      await db.player.create({data:{id:qaPlayerId,publicCode:nextCode()}});
      const route = `/notifications/campaigns/${created.body.id}/test`;
      const key = randomUUID();
      const send = () => call(SUPPORT, 'MARKETING_MANAGER', 'POST', route, {player_id:qaPlayerId}, {idem:key});
      assert.equal((await send()).body.queued, true);
      assert.equal((await send()).headers.get('idempotent-replay'), 'true');
      const rows = await db.pushOutbox.findMany({where:{campaignId:created.body.id}});
      assert.deepEqual(rows.map(row=>row.playerId),[qaPlayerId]);
      assert.equal(rows[0].status, 'PENDING');
    });

    await t.test('campaign activation requires a current per-actor preview and commits audit once', async () => {
      const valid = { name: 'fixture preview gate', title_en: 'Hello', body_en: 'Fixture only',
        title_tr: 'Merhaba', body_tr: 'Yalnızca test', destination: 'HOME',
        scheduled_at: new Date(Date.now() + 86_400_000).toISOString() };
      assert.equal((await su('POST', '/notifications/campaigns', {...valid, audience: {min_player_level:3}})).body.error.code, 'INVALID_AUDIENCE');
      const created = await su('POST', '/notifications/campaigns', {...valid, audience: {platforms:['ios'], inactive_days_min:3}});
      assert.equal(created.status, 200, JSON.stringify(created.body));
      const route = `/notifications/campaigns/${created.body.id}`;
      const activate = {status:'ACTIVE', confirm:valid.name, reason:'Isolated test activation'};
      assert.equal((await su('GET', route + '/preview')).status, 200);
      assert.equal((await su('POST', route + '/status', {status:'SCHEDULED', reason:'Future test schedule'})).status, 200);
      assert.equal((await su('POST', route + '/status', activate)).body.error.code, 'CAMPAIGN_PREVIEW_REQUIRED');
      assert.equal((await su('GET', route + '/preview')).status, 200);
      assert.equal((await call(SUPPORT, 'MARKETING_MANAGER', 'POST', route + '/status', activate)).body.error.code, 'CAMPAIGN_PREVIEW_REQUIRED');
      assert.equal((await su('POST', route + '/status', {...activate, confirm:'wrong'})).body.error.code, 'CONFIRMATION_REQUIRED');
      const idem = randomUUID();
      const started = await su('POST', route + '/status', activate, {idem});
      assert.equal(started.status, 200, JSON.stringify(started.body));
      const repeated = await su('POST', route + '/status', activate, {idem});
      assert.equal(repeated.headers.get('idempotent-replay'), 'true');
      assert.equal(await db.adminAuditLog.count({where:{action:'CAMPAIGN_ACTIVE',targetId:created.body.id}}),1);
      assert.equal(await db.pushOutbox.count({where:{campaignId:created.body.id}}),0);
      assert.equal((await su('POST', route + '/status', {status:'PAUSED', reason:'Pause fixture'})).status,200);
      assert.equal((await su('POST', route + '/status', activate)).body.error.code,'CAMPAIGN_PREVIEW_REQUIRED');
      assert.equal((await su('POST', route + '/status', {status:'CANCELLED', reason:'Cancel fixture'})).status,200);
    });

    await t.test('OS-43E.1 ads operations: transactions, SSV failures, reconciliation, kill switch', async () => {
      const id = await player();
      const requestId = `ad_e1_${randomUUID().slice(0, 8)}`;
      await db.rewardedAdGrant.create({ data: { playerId: id, requestId, placementId: 'unit', rewardType: 'shop_bonus', rewardAmount: 25, providerTransactionId: `tx-${requestId}`, status: 'GRANTED', grantedAt: new Date() } });
      await db.currencyTransaction.create({ data: { playerId: id, id: `ad:${requestId}`, transactionType: 'EARN', amount: 25, sourceType: 'rewarded_ad_shop_bonus', sourceId: requestId } });
      const listed = await call(SUPPORT, 'PLAYER_SUPPORT', 'GET', `/ads/transactions?player_id=${id}`);
      assert.equal(listed.status, 200, JSON.stringify(listed.body));
      assert.deepEqual(listed.body.items.map((row) => [row.request_id, row.status, row.reward_amount]), [[requestId, 'GRANTED', 25]]);
      assert.equal((await su('GET', `/ads/transactions?request_id=tx-${requestId}`)).body.items.length, 1);
      assert.equal((await call(VIEWER, 'ANALYTICS_VIEWER', 'GET', '/ads/transactions')).status, 403);
      assert.equal((await su('GET', '/ads/reconciliation')).body.consistent, true);
      const orphan = `ad_e1_${randomUUID().slice(0, 8)}`;
      await db.rewardedAdGrant.create({ data: { playerId: id, requestId: orphan, placementId: 'unit', rewardType: 'shop_bonus', rewardAmount: 25, status: 'GRANTED', grantedAt: new Date() } });
      const drift = await su('GET', '/ads/reconciliation');
      assert.equal(drift.body.consistent, false);
      assert.deepEqual(drift.body.granted_without_ledger.map((row) => row.requestId), [orphan]);
      await db.rewardedAdGrant.delete({ where: { requestId: orphan } });
      await db.adSsvRejection.createMany({ data: [{ code: 'SSV_INVALID_SIGNATURE' }, { code: 'SSV_INVALID_SIGNATURE' }, { code: 'SSV_EXPIRED' }] });
      const failures = await su('GET', '/ads/ssv-failures?days=1');
      assert.deepEqual(failures.body.rejected.find((row) => row.code === 'SSV_INVALID_SIGNATURE')?.count, 2);
      assert.equal(failures.body.status, 'measured');
      const compatibility = await su('GET', '/ads/compatibility');
      assert.equal(compatibility.body.applied_by_clients.status, 'unavailable');

      const before = (await su('GET', '/config/ads')).body;
      const policy = (await su('POST', '/config/ads/drafts', { payload: { interstitial_min_interval_seconds: 900, rewarded_amounts: { shop_bonus: 20 } } })).body;
      assert.equal((await su('POST', `/config/ads/${policy.version}/publish`, { reason: 'lower payout fixture' })).status, 200);
      assert.equal((await call(VIEWER, 'ANALYTICS_VIEWER', 'POST', '/ads/kill-switch', { active: true, reason: 'viewer denied' })).status, 403);
      const on = await call(SUPPORT, 'MARKETING_MANAGER', 'POST', '/ads/kill-switch', { active: true, reason: 'policy incident' });
      assert.equal(on.status, 200, JSON.stringify(on.body));
      const killed = (await su('GET', '/config/ads')).body.items.find((row) => row.status === 'PUBLISHED');
      assert.deepEqual([killed.payload.kill_switch, killed.payload.banner_enabled, killed.payload.placements], [true, false, []]);
      assert.equal(killed.payload.interstitial_min_interval_seconds, 900, 'other settings are kept');
      assert.equal((await su('POST', '/ads/kill-switch', { active: true, reason: 'second press' })).body.changed, false);
      const off = await su('POST', '/ads/kill-switch', { active: false, reason: 'incident resolved' });
      assert.equal(off.status, 200);
      const restored = (await su('GET', '/config/ads')).body.items.find((row) => row.status === 'PUBLISHED');
      assert.deepEqual(restored.payload, { interstitial_min_interval_seconds: 900, rewarded_amounts: { shop_bonus: 20 } });
      assert.ok(restored.version > before.current_version);
      assert.equal(await db.adminAuditLog.count({ where: { action: { in: ['ADS_KILL_SWITCH_ON', 'ADS_KILL_SWITCH_OFF'] } } }), 2);
    });

    await t.test('OS-43E.1 notifications: templates, policy, dead letters, expiry', async () => {
      const unsafe = (await call(SUPPORT, 'MARKETING_MANAGER', 'POST', '/config/templates/drafts', { payload: { overrides: { SEASON_STARTED: { en: 'See https://x.example', tr: 'Sezon {player}' } } } })).body;
      const preview = await su('GET', `/config/templates/${unsafe.version}/preview`);
      assert.equal(preview.body.valid, false);
      assert.ok(preview.body.errors.includes('SEASON_STARTED:EN_UNSAFE_TEXT') && preview.body.errors.includes('SEASON_STARTED:TR_UNKNOWN_VARIABLE:player'));
      assert.equal((await su('POST', `/config/templates/${unsafe.version}/publish`, { reason: 'must fail' })).status, 422);
      assert.equal((await call(SUPER, 'GAME_ADMIN', 'POST', '/config/templates/drafts', { payload: { overrides: {} } })).status, 403);
      const good = (await call(SUPPORT, 'MARKETING_MANAGER', 'POST', '/config/templates/drafts', { payload: { overrides: { SEASON_STARTED: { en: 'Season time!', tr: 'Sezon başladı!' } } } })).body;
      assert.equal((await call(SUPPORT, 'MARKETING_MANAGER', 'POST', `/config/templates/${good.version}/publish`, { reason: 'copy refresh' })).status, 200);
      const templates = (await su('GET', '/notifications/templates')).body;
      const seasonStarted = templates.items.find((item) => item.type === 'SEASON_STARTED');
      assert.deepEqual([templates.editable, seasonStarted.override.tr, seasonStarted.destination], [true, 'Sezon başladı!', 'SEASON_OVERVIEW']);
      assert.deepEqual(templates.items.find((item) => item.type === 'RANK_PROMOTION').variables, ['league']);
      const policy = (await call(SUPPORT, 'MARKETING_MANAGER', 'POST', '/config/notifications/drafts', { payload: { max_daily_reminders: 1, automations: { RETENTION_DAY_30: false } } })).body;
      assert.equal((await call(SUPPORT, 'MARKETING_MANAGER', 'POST', `/config/notifications/${policy.version}/publish`, { reason: 'gentler reminders' })).status, 200);
      assert.equal((await su('GET', '/notifications/settings')).body.live_policy.payload.max_daily_reminders, 1);

      const id = await player();
      const dead = await db.pushOutbox.create({ data: { playerId: id, kind: 'SEASON_STARTED', dedupeKey: `dl-${id}`, status: 'DEAD', attempts: 5, lastError: 'UNAVAILABLE' } });
      const listed = await call(SUPPORT, 'MARKETING_MANAGER', 'GET', '/notifications/outbox?status=DEAD');
      assert.ok(listed.body.items.some((row) => row.id === dead.id));
      assert.equal(listed.body.items[0].payload, undefined, 'payload text is not exposed');
      assert.equal((await call(SUPPORT, 'PLAYER_SUPPORT', 'POST', `/notifications/outbox/${dead.id}/retry`, { reason: 'support cannot' })).status, 403);
      const retried = await call(SUPPORT, 'MARKETING_MANAGER', 'POST', `/notifications/outbox/${dead.id}/retry`, { reason: 'provider recovered' });
      assert.equal(retried.status, 200, JSON.stringify(retried.body));
      const row = await db.pushOutbox.findUnique({ where: { id: dead.id } });
      assert.deepEqual([row.status, row.attempts], ['PENDING', 0]);
      assert.equal((await call(SUPPORT, 'MARKETING_MANAGER', 'POST', `/notifications/outbox/${dead.id}/retry`, { reason: 'again' })).body.error.code, 'OUTBOX_NOT_RETRYABLE');
      assert.equal(await db.adminAuditLog.count({ where: { action: 'NOTIFICATION_RETRIED', targetId: dead.id } }), 1);
      assert.equal((await su('GET', '/notifications/worker-runs')).status, 200);

      const campaign = (await su('POST', '/notifications/campaigns', { name: 'e1 expiry fixture', title_en: 'Hi', body_en: 'Hello', title_tr: 'Selam', body_tr: 'Merhaba',
        scheduled_at: new Date(Date.now() + 86_400_000).toISOString() })).body;
      const route = `/notifications/campaigns/${campaign.id}/status`;
      assert.equal((await su('POST', route, { status: 'SCHEDULED', reason: 'Future fixture' })).status, 200);
      assert.equal((await su('POST', route, { status: 'EXPIRED', reason: 'Event is over' })).body.status, 'EXPIRED');
      assert.equal((await su('POST', route, { status: 'ACTIVE', confirm: 'e1 expiry fixture', reason: 'too late' })).body.error.code, 'CAMPAIGN_STATE');
    });

    await t.test('bot policy validates, reduces board population and retires synthetic inventory', async () => {
      const { BotsService } = require('../dist/bots/bots.service');
      const bots = app.get(BotsService);
      const invalid = await su('POST','/config/bots/drafts',{payload:{target:501},reason:'Validate fixture'});
      assert.equal((await su('GET',`/config/bots/${invalid.body.version}/preview`)).body.valid,false);
      assert.equal((await su('POST',`/config/bots/${invalid.body.version}/publish`,{reason:'Reject fixture limits'})).status,422);
      const draft = await su('POST','/config/bots/drafts',{
        payload:{target:4,leaderboard_target:3,score_interval_minutes:5},reason:'Bound the bot inventory',
      });
      assert.equal(draft.status,200,JSON.stringify(draft.body));
      assert.equal((await su('POST',`/config/bots/${draft.body.version}/publish`,{reason:'Publish fixture limits'})).status,200);
      assert.equal(bots.visibleBotCount(2),1);
      assert.equal(bots.visibleBotCount(3),0);
      const bot = await db.botPlayer.create({data:{publicCode:'BOT-OS43F',username:'OS43F Synthetic',avatarId:'avatar_default',
        regionCode:'TR',skillLevel:'BEGINNER',playStyle:'STEADY',activityLevel:'LOW',
        preferredGameMode:'classic',scoreMultiplier:1,ratingPoints:0}});
      const route = `/bots/${bot.id}/status`;
      const change = {status:'RETIRED',reason:'Retire fixture bot'};
      assert.equal((await call(SUPPORT,'MARKETING_MANAGER','POST',route,change)).status,403);
      const idem = randomUUID();
      const retired = await su('POST',route,change,{idem});
      assert.equal(retired.status,200,JSON.stringify(retired.body));
      assert.equal(retired.body.synthetic,true);
      assert.equal(retired.body.active,false);
      assert.equal((await su('POST',route,change,{idem})).headers.get('idempotent-replay'),'true');
      assert.equal((await su('POST',route,{status:'ACTIVE',reason:'Reactivate fixture'})).body.error.code,'BOT_RETIRED');
      assert.equal(await db.adminAuditLog.count({where:{action:'BOT_STATE_CHANGED',targetId:bot.id}}),1);
    });

    await t.test('managed challenge schedules, verifies evidence, and grants exactly once', async () => {
      const { ManagedChallengeService } = require('../dist/challenges/managed.service');
      const { CompetitionService } = require('../dist/competitive-runs/competition.service');
      const service = app.get(ManagedChallengeService);
      const competition = app.get(CompetitionService);
      const definition = {kind:'DAILY',title:'Isolated trial',starts_at:new Date(Date.now()+900).toISOString(),
        ends_at:new Date(Date.now()+60_000).toISOString(),rules:{template:'REACTION_TRIAL',games:['tap_target'],
          rounds:3,difficulty:'EXPERT',min_correct:3,min_client_version:'1.1.0',attempt_limit:2,participant_limit:1,sc:25}};
      const route = '/challenges/managed';
      const created = await su('POST',route,{definition,reason:'Fixture definition'});
      assert.equal(created.status,200,JSON.stringify(created.body));
      const challengeId = created.body.id;
      const challenge = route + '/' + challengeId;
      assert.equal((await su('PATCH',challenge,{definition:{...definition,title:'Revised'},reason:'Fixture edit'})).body.version,2);
      const duplicate = await su('POST',challenge+'/duplicate',{definition:{title:'Overlapping',starts_at:definition.starts_at,
        ends_at:definition.ends_at},reason:'Overlap fixture'});
      assert.equal(duplicate.status,200,JSON.stringify(duplicate.body));
      assert.equal((await su('POST',challenge+'/status',{status:'SCHEDULED',reason:'Fixture schedule'})).status,200);
      assert.equal((await su('POST',route+'/'+duplicate.body.id+'/status',{status:'SCHEDULED',reason:'Overlap fixture'})).body.error.code,'CHALLENGE_OVERLAP');
      assert.equal((await su('PATCH',challenge,{definition,reason:'Frozen fixture'})).body.error.code,'CHALLENGE_FROZEN');
      const human = await player();
      await new Promise(resolve=>setTimeout(resolve,1000));
      await Promise.all([service.reconcile(),service.reconcile()]);
      await assert.rejects(competition.issueManaged(human,challengeId,{client_version:'1.0.7',idempotency_key:randomUUID()}),/compatible client/i);
      const input = {client_version:'1.1.0',idempotency_key:randomUUID()};
      const run = await competition.issueManaged(human,challengeId,input);
      const repeated = await competition.issueManaged(human,challengeId,input);
      assert.equal(repeated.run_id,run.run_id);
      const second = await competition.issueManaged(human,challengeId,{...input,idempotency_key:randomUUID()});
      assert.equal(second.seed,run.seed);
      await assert.rejects(competition.issueManaged(human,challengeId,{...input,idempotency_key:randomUUID()}),/attempt limit/i);
      const outsider = await player();
      await assert.rejects(competition.issueManaged(outsider,challengeId,{...input,idempotency_key:randomUUID()}),/participant limit/i);
      const practice = await competition.issueManaged(outsider,challengeId,{...input,practice:true,idempotency_key:randomUUID()});
      assert.notEqual(practice.seed,run.seed);
      for (const attempt of [run,second,practice]) {
        await competition.begin(attempt===practice ? outsider : human,attempt.run_id,attempt.ticket);
        const evidence = attempt.rounds.map(round=>({round_id:round.round_id,microgame_id:round.microgame_id,
          challenge_digest:round.challenge_digest,outcome:'success',active_elapsed_ms:100,
          inputs:[{x:round.x,y:round.y,at_ms:100}],pause_intervals:[]}));
        const submit = {ticket:attempt.ticket,rounds:evidence,ruleset_version:2,session_duration_ms:300,
          final_score:3,completion_reason:'completed',idempotency_key:randomUUID()};
        const result = await competition.submit(attempt===practice ? outsider : human,attempt.run_id,submit);
        assert.equal(result.status,'ACCEPTED',JSON.stringify(result));
        assert.equal(result.qualified,attempt!==practice);
        if (attempt===run) {
          await assert.rejects(competition.submit(human,attempt.run_id,{...submit,ruleset_version:1}),/competitive run request/i);
          await assert.rejects(competition.submit(human,attempt.run_id,{...submit,idempotency_key:randomUUID()}),/competitive run request/i);
          const signals = await su('GET','/integrity/signals?code=DUPLICATE_SUBMISSION');
          assert.equal(signals.body.items[0].runId,attempt.run_id);
          assert.equal((await call(VIEWER,'ANALYTICS_VIEWER','GET','/integrity/signals')).status,403);
          assert.equal((await su('POST','/integrity/signals/'+attempt.run_id+'/review',{
            code:'DUPLICATE_SUBMISSION',decision:'CLEAR',reason:'Fixture retry review',
          })).body.status,'CLEARED');
          assert.equal(await db.competitiveRiskSignal.count({where:{runId:attempt.run_id}}),2);
        }
      }
      // A deletion hold makes the pending grant fail atomically. Release the fixture for retry.
      await db.player.update({where:{id:human},data:{deletingAt:new Date()}});
      await service.reconcile();
      const failures = await su('GET',challenge+'/reward-failures');
      assert.equal(failures.status,200,JSON.stringify(failures.body));
      assert.equal(failures.body.items[0].failureCode,'GRANT_FAILED');
      assert.equal(await db.currencyTransaction.count({where:{sourceId:challengeId}}),0);
      await db.player.update({where:{id:human},data:{deletingAt:null}});
      const retry = {player_id:human,reason:'Fixture account active again'};
      assert.equal((await call(VIEWER,'ANALYTICS_VIEWER','POST',challenge+'/retry-reward',retry)).status,403);
      assert.equal((await su('POST',challenge+'/retry-reward',retry)).status,200);
      await Promise.all([service.reconcile(),service.reconcile()]);
      assert.equal(await db.currencyTransaction.count({where:{sourceId:challengeId,sourceType:'managed_challenge'}}),1);
      assert.equal((await db.currencyWallet.findUnique({where:{playerId:human}})).balance,25);
      await service.reconcile(new Date(definition.ends_at));
      assert.equal((await su('POST',challenge+'/status',{status:'ARCHIVED',reason:'Archive fixture'})).status,200);
    });

    await t.test('competition config publication rolls back and snapshots AI policy', async () => {
      const { MatchmakingService } = require('../dist/matchmaking/matchmaking.service');
      const { Config } = require('../dist/config/config');
      const service = app.get(MatchmakingService);
      const config = app.get(Config);
      const draft = {payload:{rounds:4,timeout_seconds:30,fallback_seconds:15,categories:['reaction']},min_client_version:'1.1.0',reason:'AI fixture'};
      const denied = await call(SUPPORT,'MARKETING_MANAGER','POST','/config/ai/drafts',draft);
      assert.equal(denied.status,403);
      const saved = await su('POST','/config/ai/drafts',draft);
      assert.equal(saved.status,200,JSON.stringify(saved.body));
      const version = saved.body.version;
      assert.equal((await su('GET',`/config/ai/${version}/preview`)).body.valid,true);
      assert.equal((await su('POST',`/config/ai/${version}/publish`,{reason:'AI fixture publish'})).status,200);
      const p = await player();
      const create = {ai_policy_version:1,client_version:'1.1.0',idempotency_key:randomUUID()};
      const battle = await service.createAiSession(p,create);
      assert.equal(battle.rounds,4);
      assert.ok(battle.round_manifest.every(row=>['tap_target','dont_tap'].includes(row.microgame_id)));
      const next = await su('POST','/config/ai/drafts',{payload:{ai_battle:false,rounds:6},reason:'Disable AI fixture'});
      assert.equal((await su('POST',`/config/ai/${next.body.version}/publish`,{reason:'Disable new sessions'})).status,200);
      assert.equal(config.enabled('FEATURE_AI_BATTLE'),false);
      assert.equal((await service.start(p,battle.id)).session.rounds,4);
      assert.equal((await service.completeBot(p,battle.id,{correct:1,incorrect:1,timeouts:2,score:1})).affects_ranked,false);
      const rollback = await su('POST','/config/ai/rollback',{to_version:version,reason:'Restore fixture policy'});
      assert.equal(rollback.status,200,JSON.stringify(rollback.body));
      assert.ok(rollback.body.published.version>next.body.version);
      assert.equal(config.enabled('FEATURE_AI_RANKED_MATCHES'),false);
    });

    await t.test('public analytics ingests authenticated batches and rejects unknown fields', async () => {
      const path = base+'/api/v1/analytics/events';
      const post = (body,auth) => fetch(path,{method:'POST',
        headers:{'content-type':'application/json',...(auth?{authorization:auth}:{})},body:JSON.stringify(body)});
      assert.equal((await post({version:1,events:[]})).status,401);
      const { FirebaseService } = require('../dist/auth/firebase.service');
      const { Config } = require('../dist/config/config');
      const config = app.get(Config);
      const firebase = app.get(FirebaseService);
      const verify = firebase.verify;
      const uid = 'analytics-fixture-'+randomUUID();
      await player({identity:{create:{firebaseUid:uid}}});
      firebase.verify = async ()=>({uid,firebase:{sign_in_provider:'anonymous'}});
      const event = {id:randomUUID(),type:'activity',at:new Date().toISOString(),platform:'android',locale:'en',app_version:'90.0.1'};
      const now = {version:1,events:[event]};
      try {
        config.rateLimitEnabled = true;
        const ok = await post(now,'Bearer fixture');
        assert.equal(ok.status,201,JSON.stringify(await ok.clone().json()));
        assert.equal((await ok.json()).accepted,1);
        assert.equal((await (await post(now,'Bearer fixture')).json()).duplicates,1);
        assert.equal((await post({version:1,events:[{...event,credential:'never retained'}]},'Bearer fixture')).status,400);
        const oversized = await post({version:1,events:[{...event,ignored:'x'.repeat(33_000)}]},'Bearer fixture');
        assert.equal(oversized.status,413);
        for (let n=0;n<3;n++) assert.equal((await post(now,'Bearer fixture')).status,201);
        assert.equal((await post(now,'Bearer fixture')).status,429);
      } finally {
        firebase.verify = verify;
        config.rateLimitEnabled = false;
      }
    });

    await t.test('analytics deduplicates offline observations, computes cohorts and excludes synthetic accounts', async () => {
      const { AnalyticsService } = require('../dist/analytics/analytics.service');
      const analytics = app.get(AnalyticsService);
      const human = await player();
      const unrelated = await player();
      const hours = (n) => n*3600_000;
      const day = new Date();
      day.setUTCHours(0,0,0,0);
      day.setUTCDate(day.getUTCDate()-4);
      const event = (type,offset,extra={}) => ({id:randomUUID(),type,at:new Date(day.valueOf()+hours(offset)).toISOString(),
        platform:'ios',locale:'tr',app_version:'99.0.1',...extra});
      const session_id = randomUUID();
      const events = [event('session_start',1,{session_id}),event('session_end',2,{session_id,duration_ms:15_000}),
        event('activity',25),event('activity',73),event('minigame_selected',2,{session_id,game:'tap_target',mode:'classic',difficulty:2}),
        event('minigame_selected',3,{session_id,game:'tap_target',mode:'classic',difficulty:2}),
        event('minigame_outcome',3,{game:'tap_target',mode:'classic',difficulty:2,outcome:'success',reaction_ms:200}),
        event('minigame_outcome',3,{game:'tap_target',mode:'classic',difficulty:2,outcome:'success',reaction_ms:400}),
        ...['started','tutorial_started','tutorial_completed','first_game_completed','completed']
          .map((stage,index)=>event('onboarding',1+index/10,{stage}))];
      const batch = {version:1,events};
      const results = await Promise.all([analytics.ingest(human,batch),analytics.ingest(human,batch)]);
      assert.equal(results.reduce((n,v)=>n+v.accepted,0),events.length);
      assert.equal(results.reduce((n,v)=>n+v.duplicates,0),events.length);
      await analytics.ingest(unrelated,{version:1,events:[{...events[0],locale:'en'}]});
      const bot = await db.botPlayer.findFirstOrThrow();
      await assert.rejects(analytics.ingest(bot.id,batch));
      const q = '&locale=tr&platform=ios&app_version=99.0.1';
      const response = await call(VIEWER,'ANALYTICS_VIEWER','GET','/analytics/overview?from='+encodeURIComponent(day.toISOString())+q);
      assert.equal(response.status,200,JSON.stringify(response.body));
      const observed = response.body.client_reported;
      assert.equal(observed.activity.value.mau,1);
      assert.equal(observed.sessions.value.average_ms,15000);
      assert.equal(observed.onboarding.value.conversion_rate,1);
      const d = offset=>observed.retention.value.find(row=>row.day===offset);
      assert.equal(d(1).returned,1);
      assert.equal(d(3).rate,1);
      assert.equal(d(7).rate,null);
      assert.equal(response.body.server_verified.economy.status,'unavailable');
      const mini = await su('GET','/analytics/minigames?mode=classic&difficulty=2'+q);
      assert.equal(mini.status,200,JSON.stringify(mini.body));
      assert.equal(mini.body.items[0].p50,300);
      assert.equal(mini.body.items[0].p95,390);
      assert.equal(mini.body.items[0].repetition_rate,1);
      assert.equal(mini.body.items[0].family,'reflex');
      const rotation = await player();
      const chosen = [['tap_target','none'],['odd_word','none'],['real_word','none'],['missing_letter','family'],['tap_target','small_pool']];
      await analytics.ingest(rotation,{version:1,events:[
        ...chosen.map(([game,relaxed],index)=>event('minigame_selected',5+index/100,{session_id,game,mode:'survival',difficulty:1,
          fingerprint:game==='tap_target' ? 7 : 100+index,relaxed,rejected:index===4 ? 5 : 0})),
        event('minigame_selected',6,{session_id,game:'tap_target',mode:'practice',difficulty:1}),
        event('minigame_outcome',6,{game:'odd_word',mode:'survival',difficulty:1,outcome:'success',reaction_ms:500}),
        event('minigame_outcome',6,{game:'odd_word',mode:'survival',difficulty:1,outcome:'abandoned'})]});
      const diversity = (await su('GET','/analytics/minigames?mode=survival'+q)).body.diversity;
      assert.deepEqual([diversity.status,diversity.selections,diversity.sessions,diversity.unique_games_per_session],['measured',5,1,4]);
      assert.deepEqual([diversity.repeated_10,diversity.family_streaks,diversity.repeated_mechanic],[1,1,0]);
      assert.deepEqual([diversity.challenge_variation_rate,diversity.failed_generation_rate,diversity.completion_rate],[0.8,0.5,0.5]);
      assert.equal(diversity.average_reaction_ms,500);
      assert.deepEqual(diversity.categories.map(row=>[row.family,row.selections]),[['language',3],['reflex',2]]);
      assert.equal(diversity.relaxed.find(row=>row.reason==='none').share,0.6);
      const empty = (await su('GET','/analytics/minigames?mode=extreme'+q)).body.diversity;
      assert.deepEqual([empty.status,empty.repetition_rate,empty.completion_rate],['unavailable',null,null]);
      assert.equal((await call(SUPPORT,'PLAYER_SUPPORT','GET','/analytics/overview')).status,403);
      await db.analyticsEvent.update({where:{playerId_id:{playerId:human,id:events[0].id}},
        data:{occurredAt:new Date(Date.now()-121*24*hours(1))}});
      assert.equal(await analytics.prune(),1);
    });

    await t.test('moderation enforces linked evidence, priority, confirmation and audited warning replay', async () => {
      const reporterId = await player();
      const targetId = await player();
      const unrelated = await player();
      const start = {partition:'fixture',config:{},seed:'fixture',expiresAt:new Date(Date.now()+60_000)};
      const [report,run,foreign] = await Promise.all([
        db.playerReport.create({data:{reporterId,targetId,category:'SUSPECTED_CHEATING'}}),
        db.competitiveRun.create({data:{...start,playerId:targetId}}),
        db.competitiveRun.create({data:{...start,playerId:unrelated}}),
      ]);
      const path = '/moderation/reports/'+report.id;
      const reason = 'Review fixture allegation';
      assert.equal((await su('PATCH',path,{evidence:[{type:'RUN',id:foreign.id}],reason})).status,404);
      const queued = await su('PATCH',path,{priority:'HIGH',assigned_to:'moderator-fixture',status:'IN_REVIEW',
        evidence:[{type:'RUN',id:run.id}],reason});
      assert.equal(queued.status,200,JSON.stringify(queued.body));
      assert.equal((await su('GET','/moderation/reports?priority=HIGH')).body.items[0].id,report.id);
      const evidence = await su('GET',path+'/evidence/RUN/'+run.id);
      assert.equal(evidence.body.evidence.id,run.id);
      assert.equal(Object.hasOwn(evidence.body.evidence,'seed'),false);
      const closed = {status:'ACTIONED',resolution:'WARNING',reason};
      assert.equal((await su('PATCH',path,closed)).status,409);
      assert.equal((await su('PATCH',path,{...closed,confirm:report.id})).status,200);
      const warning = {confirm:report.id,reason,title_en:'Warning',body_en:'Please follow the rules',
        title_tr:'Uyarı',body_tr:'Lütfen kurallara uyun'};
      assert.equal((await call(SUPPORT,'PLAYER_SUPPORT','POST',path+'/warnings',warning)).status,403);
      const idem = randomUUID();
      assert.equal((await su('POST',path+'/warnings',warning,{idem})).status,200);
      assert.equal((await su('POST',path+'/warnings',warning,{idem})).headers.get('idempotent-replay'),'true');
      assert.equal((await su('GET',path)).body.history.filter(row=>row.action==='REPORT_WARNING_ISSUED').length,1);
      assert.equal(await db.socialNotification.count({where:{playerId:targetId,kind:'SUPPORT_MESSAGE'}}),1);
      assert.equal(await db.playerSuspension.count({where:{playerId:targetId}}),0);
      assert.equal((await su('POST',path+'/notes',{body:'Internal fixture note',reason})).status,200);
      assert.equal((await su('POST',`/players/${targetId}/suspend`,{kind:'PERMANENT',reason})).status,409);
      const suspension = await su('POST',`/players/${targetId}/suspend`,{kind:'PERMANENT',reason,confirm:targetId});
      assert.equal(suspension.status,200,JSON.stringify(suspension.body));
      const appeal = '/moderation/suspensions/'+suspension.body.suspension.id;
      assert.equal((await su('POST',appeal+'/appeal',{note:'Support review fixture',reason})).status,200);
      assert.equal((await su('POST',appeal+'/appeal-decision',{decision:'OVERTURNED',reason,confirm:randomUUID()})).status,409);
      assert.equal((await su('POST',appeal+'/appeal-decision',{decision:'OVERTURNED',reason,confirm:suspension.body.suspension.id})).status,200);
    });

    await t.test('audit log is append-only and readable', async () => {
      const list = await su('GET', '/audit?limit=5');
      assert.equal(list.status, 200);
      assert.ok(list.body.items.length > 0);
      assert.ok(!JSON.stringify(list.body).includes(SUPER.secret));
      const row = await db.adminAuditLog.findFirst();
      await assert.rejects(db.adminAuditLog.update({ where: { id: row.id }, data: { action: 'TAMPERED' } }), /append-only/i);
      await assert.rejects(db.adminAuditLog.delete({ where: { id: row.id } }), /append-only/i);
    });
  } finally {
    await db.$disconnect();
    await app.close();
  }
});
