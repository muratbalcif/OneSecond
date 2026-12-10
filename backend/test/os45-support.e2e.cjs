const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomBytes, randomUUID } = require('node:crypto');

const dbUrl = process.env.OS10_TEST_DATABASE_URL;
const tag = randomBytes(3).toString('hex');
const SUPPORT = { id: 'os45-support', secret: randomBytes(24).toString('hex') };
const VIEWER = { id: 'os45-viewer', secret: randomBytes(24).toString('hex') };
const PNG = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), randomBytes(64)]).toString('base64');

test('OS-45 support tickets: player ↔ admin over HTTP against PostgreSQL', { skip: !dbUrl, timeout: 120_000 }, async (t) => {
  Object.assign(process.env, {
    NODE_ENV: 'test', FEATURE_ONLINE_AUTH: 'true', FEATURE_ADMIN_API: 'true',
    FIREBASE_PROJECT_ID: 'os45-local-test', RATE_LIMIT_ENABLED: 'false', NOTIFICATION_WORKER_ENABLED: 'false',
    COMPETITIVE_TICKET_SIGNING_KEY: randomBytes(32).toString('hex'),
    ADMIN_API_KEYS: [`${SUPPORT.id}:${SUPPORT.secret}:PLAYER_SUPPORT`, `${VIEWER.id}:${VIEWER.secret}:ANALYTICS_VIEWER`].join(','),
  });
  const { FirebaseService } = require('../dist/auth/firebase.service');
  FirebaseService.prototype.verify = async (header) => {
    const [provider, uid] = String(header ?? '').replace(/^Bearer /, '').split('.');
    if (!uid) { const { ApiError } = require('../dist/common/http'); throw new ApiError(401, 'AUTH_REQUIRED', 'test'); }
    return { uid, firebase: { sign_in_provider: provider } };
  };
  const { sign } = require('../dist/admin/admin-auth');
  const { createApi } = require('../dist/main');
  const { PrismaService } = require('../dist/common/prisma.service');
  const app = await createApi();
  await app.listen(0, '127.0.0.1');
  const origin = await app.getUrl();
  const db = app.get(PrismaService);

  async function send(url, init) {
    const res = await fetch(url, init);
    const text = await res.text();
    return { status: res.status, body: text ? JSON.parse(text) : null };
  }
  const api = (uid, method, route, body) => send(`${origin}/api/v1${route}`, {
    method, headers: { authorization: `Bearer anonymous.${uid}`, ...(body ? { 'content-type': 'application/json' } : {}) },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  function admin(key, role, method, route, body) {
    const raw = body === undefined ? '' : JSON.stringify(body);
    const path = `/api/v1/admin${route}`;
    const timestamp = String(Math.floor(Date.now() / 1000));
    const nonce = randomBytes(12).toString('base64url');
    const actorId = `studio-${key.id}`;
    const headers = {
      'X-Admin-Key-Id': key.id, 'X-Admin-Timestamp': timestamp, 'X-Admin-Nonce': nonce, 'X-Admin-Actor': actorId, 'X-Admin-Role': role,
      'X-Admin-Signature': sign(key.secret, { timestamp, nonce, method, path, body: raw, actorId, role }),
      ...(raw ? { 'content-type': 'application/json' } : {}), ...(method !== 'GET' ? { 'Idempotency-Key': randomUUID() } : {}),
    };
    return send(origin + path, { method, headers, ...(raw ? { body: raw } : {}) });
  }
  const staff = (method, route, body) => admin(SUPPORT, 'PLAYER_SUPPORT', method, route, body);

  const A = `os45-a-${tag}`;
  const B = `os45-b-${tag}`;
  try {
    for (const uid of [A, B]) assert.equal((await api(uid, 'POST', '/auth/bootstrap')).status, 200);
    let ticketId;

    await t.test('player creates a ticket with screenshot; diagnostics only with consent; secrets scrubbed', async () => {
      const bad = await api(A, 'POST', '/support/tickets', { category: 'NOPE', subject: 'Hi', description: 'x' });
      assert.equal(bad.status, 400);
      const res = await api(A, 'POST', '/support/tickets', {
        category: 'PURCHASE', subject: 'Coins missing', locale: 'tr',
        description: 'I bought coins but they never arrived. password: hunter22', screenshot: PNG,
        share_diagnostics: true, diagnostics: { app_version: '1.4.0', platform: 'android', auth_token: 'leak' },
      });
      assert.equal(res.status, 201, JSON.stringify(res.body));
      ticketId = res.body.id;
      assert.equal(res.body.status, 'OPEN');
      assert.equal(res.body.messages.length, 1);
      assert.ok(!res.body.messages[0].body.includes('hunter22'));
      assert.equal(res.body.messages[0].attachments[0].mime, 'image/png');
      const row = await db.supportTicket.findUnique({ where: { id: ticketId } });
      assert.deepEqual(row.diagnostics, { app_version: '1.4.0', platform: 'android' });
      const noConsent = await api(A, 'POST', '/support/tickets', { category: 'OTHER', subject: 'Second', description: 'Another question here', diagnostics: { app_version: '1' } });
      assert.equal((await db.supportTicket.findUnique({ where: { id: noConsent.body.id } })).diagnostics, null);
    });

    await t.test('ownership: another player cannot read, reply or download', async () => {
      assert.equal((await api(B, 'GET', `/support/tickets/${ticketId}`)).status, 404);
      assert.equal((await api(B, 'POST', `/support/tickets/${ticketId}/messages`, { body: 'hi' })).status, 404);
      const own = await api(A, 'GET', `/support/tickets/${ticketId}`);
      const attachment = own.body.messages[0].attachments[0].id;
      assert.equal((await api(B, 'GET', `/support/attachments/${attachment}`)).status, 404);
      assert.equal((await api(A, 'GET', `/support/attachments/${attachment}`)).body.data_base64, PNG);
      assert.equal((await api(B, 'GET', '/support/tickets')).body.items.length, 0);
    });

    await t.test('RBAC: analytics viewer cannot see support tickets', async () => {
      assert.equal((await admin(VIEWER, 'ANALYTICS_VIEWER', 'GET', '/support/summary')).status, 403);
    });

    await t.test('admin reply notifies the player, internal notes stay hidden, audit is written', async () => {
      const list = await staff('GET', `/support/tickets?status=OPEN&category=PURCHASE&q=${encodeURIComponent('coins')}`);
      assert.equal(list.status, 200);
      assert.ok(list.body.items.some((item) => item.id === ticketId));
      const detail = await staff('GET', `/support/tickets/${ticketId}`);
      assert.equal(detail.body.player.id.length, 36);
      assert.ok(Array.isArray(detail.body.purchases));
      assert.equal((await staff('POST', `/support/tickets/${ticketId}/notes`, { body: 'Checked Play console, order pending.' })).status, 200);
      assert.equal((await staff('POST', `/support/tickets/${ticketId}/priority`, { priority: 'HIGH' })).body.priority, 'HIGH');
      assert.equal((await staff('POST', `/support/tickets/${ticketId}/assign`, { assignee_id: 'studio-os45-support' })).body.assignee_id, 'studio-os45-support');
      const replied = await staff('POST', `/support/tickets/${ticketId}/reply`, { body: 'Thanks! Could you send the order number (GPA.…)?' });
      assert.equal(replied.status, 200);
      assert.equal(replied.body.status, 'WAITING_FOR_USER');
      const actions = replied.body.audit.map((a) => a.action);
      for (const action of ['SUPPORT_TICKET_REPLIED', 'SUPPORT_TICKET_ASSIGNED', 'SUPPORT_TICKET_PRIORITY', 'SUPPORT_TICKET_NOTE']) assert.ok(actions.includes(action), action);

      const player = await db.player.findFirst({ where: { identity: { firebaseUid: A } } });
      const inbox = await db.socialNotification.findFirst({ where: { playerId: player.id, kind: 'SUPPORT_TICKET_REPLY' } });
      assert.equal(inbox.destination, 'SUPPORT_TICKET');
      assert.equal(inbox.entityId, ticketId);

      const seen = await api(A, 'GET', `/support/tickets/${ticketId}`);
      assert.equal(seen.body.has_unread_reply, false);
      assert.deepEqual(seen.body.messages.map((m) => m.author), ['player', 'support']);
      assert.ok(!JSON.stringify(seen.body).includes('Play console'));
      assert.ok(!JSON.stringify(seen.body).includes('studio-os45'));
    });

    await t.test('lifecycle: reply reopens, resolve, close, closed refuses replies, reopen', async () => {
      assert.equal((await api(A, 'POST', `/support/tickets/${ticketId}/messages`, { body: 'GPA.1234' })).body.status, 'OPEN');
      assert.equal((await staff('POST', `/support/tickets/${ticketId}/status`, { status: 'IN_PROGRESS' })).body.status, 'IN_PROGRESS');
      assert.equal((await staff('POST', `/support/tickets/${ticketId}/status`, { status: 'RESOLVED', reason: 'Grant recovered' })).body.status, 'RESOLVED');
      assert.equal((await staff('POST', `/support/tickets/${ticketId}/status`, { status: 'WAITING_FOR_USER' })).status, 409);
      assert.equal((await api(A, 'POST', `/support/tickets/${ticketId}/close`)).body.status, 'CLOSED');
      const refused = await api(A, 'POST', `/support/tickets/${ticketId}/messages`, { body: 'one more' });
      assert.equal(refused.body.error.code, 'TICKET_CLOSED');
      assert.equal((await staff('POST', `/support/tickets/${ticketId}/reply`, { body: 'x' })).status, 409);
      assert.equal((await staff('POST', `/support/tickets/${ticketId}/status`, { status: 'OPEN', reason: 'Player wrote again' })).body.status, 'OPEN');
      const history = (await api(A, 'GET', `/support/tickets/${ticketId}`)).body.status_history.map((e) => e.status);
      assert.deepEqual(history, ['OPEN', 'WAITING_FOR_USER', 'OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED', 'OPEN']);
      const summary = await staff('GET', '/support/summary');
      assert.ok(summary.body.by_status.OPEN >= 1);
    });

    await t.test('open-ticket cap', async () => {
      for (let i = 0; i < 3; i += 1) {
        await api(A, 'POST', '/support/tickets', { category: 'FEEDBACK', subject: `Idea ${i}`, description: 'A suggestion for the game' });
      }
      const capped = await api(A, 'POST', '/support/tickets', { category: 'FEEDBACK', subject: 'Too many', description: 'A suggestion for the game' });
      assert.equal(capped.body.error.code, 'TOO_MANY_OPEN_TICKETS');
    });
  } finally {
    await app.close();
  }
});
