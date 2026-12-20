const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomBytes } = require('node:crypto');

const dbUrl = process.env.OS10_TEST_DATABASE_URL;
const tag = randomBytes(3).toString('hex');

test('OS-51 invite a friend: 100 SC inviter / 300 SC invitee, once, server-side', { skip: !dbUrl, timeout: 120_000 }, async () => {
  Object.assign(process.env, {
    NODE_ENV: 'test', FEATURE_ONLINE_AUTH: 'true', FEATURE_SOFT_CURRENCY: 'true', FIREBASE_PROJECT_ID: 'os51-local-test', RATE_LIMIT_ENABLED: 'false',
    NOTIFICATION_WORKER_ENABLED: 'false', COMPETITIVE_TICKET_SIGNING_KEY: randomBytes(32).toString('hex'),
  });
  const { FirebaseService } = require('../dist/auth/firebase.service');
  FirebaseService.prototype.verify = async (header) => {
    const uid = String(header ?? '').replace(/^Bearer anonymous\./, '');
    return { uid, firebase: { sign_in_provider: 'anonymous' } };
  };
  const { createApi } = require('../dist/main');
  const app = await createApi();
  await app.listen(0, '127.0.0.1');
  const origin = await app.getUrl();
  const api = async (uid, method, route, body) => {
    const res = await fetch(`${origin}/api/v1${route}`, { method,
      headers: { authorization: `Bearer anonymous.${uid}`, ...(body ? { 'content-type': 'application/json' } : {}) },
      ...(body ? { body: JSON.stringify(body) } : {}) });
    return { status: res.status, body: await res.json() };
  };
  const balance = async (uid) => (await api(uid, 'GET', '/economy/wallet')).body.balance;
  const [A, B, C] = ['a', 'b', 'c'].map((x) => `os51-${x}-${tag}`);
  try {
    for (const uid of [A, B, C]) assert.equal((await api(uid, 'POST', '/auth/bootstrap')).status, 200);
    const inviter = (await api(A, 'GET', '/referrals/me')).body;
    assert.match(inviter.code, /^[A-Z0-9-]{4,16}$/);
    assert.equal(inviter.can_redeem, true);
    const [a0, b0] = [await balance(A), await balance(B)];

    assert.equal((await api(A, 'POST', '/referrals/redeem', { code: inviter.code })).body.error.code, 'OWN_CODE');
    assert.equal((await api(B, 'POST', '/referrals/redeem', { code: 'ZZZZ99' })).body.error.code, 'CODE_NOT_FOUND');
    const ok = await api(B, 'POST', '/referrals/redeem', { code: inviter.code.slice(3).toLowerCase() });
    assert.equal(ok.status, 200);
    assert.equal(ok.body.reward_sc, 300);
    assert.equal(await balance(B), b0 + 300);
    assert.equal(await balance(A), a0 + 100);
    assert.equal((await api(B, 'POST', '/referrals/redeem', { code: inviter.code })).body.error.code, 'ALREADY_REDEEMED');
    const invitee = (await api(B, 'GET', '/referrals/me')).body;
    assert.equal((await api(A, 'POST', '/referrals/redeem', { code: invitee.code })).body.error.code, 'MUTUAL_INVITE');
    assert.equal((await api(A, 'GET', '/referrals/me')).body.invited, 1);
    assert.equal((await api(B, 'GET', '/referrals/me')).body.can_redeem, false);
    assert.equal(await balance(A), a0 + 100);
  } finally {
    await app.close();
  }
});
