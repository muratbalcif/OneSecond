const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomBytes, randomUUID } = require('node:crypto');

const dbUrl = process.env.OS10_TEST_DATABASE_URL;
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
    FEATURE_SOFT_CURRENCY: 'true', FIREBASE_PROJECT_ID: 'os43-local-test', RATE_LIMIT_ENABLED: 'false',
    COMPETITIVE_TICKET_SIGNING_KEY: randomBytes(32).toString('hex'),
    ADMIN_API_KEYS: [
      `${SUPER.id}:${SUPER.secret}:SUPER_ADMIN|GAME_ADMIN`,
      `${VIEWER.id}:${VIEWER.secret}:ANALYTICS_VIEWER`,
      `${SUPPORT.id}:${SUPPORT.secret}:PLAYER_SUPPORT|MARKETING_MANAGER`,
    ].join(','),
    ADMIN_LARGE_GRANT_SC: '5000', ADMIN_MAX_GRANT_SC: '100000',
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
      const first = await su('POST', `/runs/${run.id}/invalidate`, { reason: 'cheat confirmed' });
      assert.equal(first.status, 200);
      assert.equal(first.body.duplicate, false);
      const second = await su('POST', `/runs/${run.id}/invalidate`, { reason: 'cheat confirmed' });
      assert.equal(second.body.duplicate, true);
      assert.equal(await db.competitiveScore.count({ where: { runId: run.id } }), 0);
      assert.equal((await su('POST', `/players/${id}/rp-corrections`, { delta: 9000, reason: 'too big' })).status, 400);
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
      const v2 = await su('POST', '/config/ads/drafts', { payload: { interstitial_min_interval_seconds: 600 } });
      await su('POST', `/config/ads/${v2.body.version}/publish`, { reason: 'even calmer' });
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

    await t.test('campaign test sends only reach configured QA players', async () => {
      const created = await call(SUPPORT, 'MARKETING_MANAGER', 'POST', '/notifications/campaigns', {
        name: 'os43-e2e', title_en: 'Hi', body_en: 'Hello', title_tr: 'Selam', body_tr: 'Merhaba',
      });
      assert.equal(created.status, 200, JSON.stringify(created.body));
      const test = await call(SUPPORT, 'MARKETING_MANAGER', 'POST', `/notifications/campaigns/${created.body.id}/test`, { player_id: randomUUID() });
      assert.equal(test.body.error.code, 'NOT_A_TEST_PLAYER');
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
