const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomBytes } = require('node:crypto');

// Needs the Firebase Auth emulator as well:
// LC_ALL=C firebase emulators:exec --only auth --project demo-recovery "sh test/run-isolated.sh"
const emulator = process.env.FIREBASE_AUTH_EMULATOR_HOST;
const dbUrl = process.env.OS10_TEST_DATABASE_URL;
const project = 'demo-recovery';
const tag = randomBytes(3).toString('hex');

test('recovery email through Firebase: verify, reset by link, old password dies, no disclosure', {
  skip: !dbUrl || !emulator, timeout: 120_000,
}, async () => {
  Object.assign(process.env, {
    NODE_ENV: 'test', FEATURE_ONLINE_AUTH: 'true', FEATURE_USERNAME_AUTH: 'true', FEATURE_ACCOUNT_RECOVERY: 'true',
    FEATURE_RECOVERY_EMAIL: 'true', FIREBASE_PROJECT_ID: project, RATE_LIMIT_ENABLED: 'true', FIREBASE_WEB_API_KEY: '',
    RATE_LIMIT_IP_PER_MINUTE: '1000', RATE_LIMIT_LOOKUP_PER_MINUTE: '1000', RATE_LIMIT_UID_PER_MINUTE: '1000',
    NOTIFICATION_WORKER_ENABLED: 'false', COMPETITIVE_TICKET_SIGNING_KEY: randomBytes(32).toString('hex'),
  });
  const { Config } = require('../dist/config/config');
  assert.throws(() => new Config(), /FIREBASE_WEB_API_KEY/);
  process.env.FIREBASE_WEB_API_KEY = 'test-key';

  const { createApi } = require('../dist/main');
  const app = await createApi();
  await app.listen(0, '127.0.0.1');
  const origin = await app.getUrl();
  const json = async (url, body, headers = {}) => {
    const res = await fetch(url, body === undefined ? { headers } : {
      method: 'POST', headers: { 'content-type': 'application/json', ...headers }, body: JSON.stringify(body) });
    const data = await res.json();
    return { status: res.status, data, code: data.error?.code };
  };
  const toolkit = (action, body) => json(`http://${emulator}/identitytoolkit.googleapis.com/v1/accounts:${action}?key=test-key`, body);
  const post = (route, body, idToken) => json(`${origin}/api/v1/auth/${route}`, body, idToken ? { authorization: `Bearer ${idToken}` } : {});
  const session = async (custom) => (await toolkit('signInWithCustomToken', { token: custom, returnSecureToken: true })).data.idToken;
  const mails = async (email) => (await json(`http://${emulator}/emulator/v1/projects/${project}/oobCodes`)).data.oobCodes
    .filter((entry) => entry.email === email);
  const waitMail = async (email, type) => {
    for (let i = 0; i < 100; i += 1) {
      const found = (await mails(email)).filter((entry) => entry.requestType === type).at(-1);
      if (found) return found;
      await new Promise((r) => setTimeout(r, 30));
    }
    throw new Error(`no ${type} mail`);
  };
  const login = (username, password) => post('login', { username, password });
  const register = async (username, password) => {
    const created = await post('register', { username, password });
    assert.equal(created.status, 200, JSON.stringify(created.data));
    return { token: await session(created.data.custom_token), id: created.data.player.id, code: created.data.recovery_code };
  };
  const username = `mail_${tag}`;
  const address = `${tag}@example.test`;
  try {
    for (let i = 0; i < 100 && (await fetch(`${origin}/api/v1/health/ready`)).status !== 200; i += 1) {
      await new Promise((r) => setTimeout(r, 100));
    }
    const owner = await register(username, 'first-pass');
    const squatter = await register(`squat_${tag}`, 'squat-pass');
    const add = (password, email, token) => post('recovery/email', { password, email, language: 'tr' }, token);

    assert.equal((await add('first-pass', address)).status, 401);
    const denied = await add('not-this', address, owner.token);
    assert.deepEqual([denied.status, denied.code], [403, 'INVALID_CREDENTIALS']);
    assert.equal((await add('first-pass', 'nope', owner.token)).code, 'INVALID_REQUEST');

    // An unverified claim by someone else does not block the real owner.
    assert.equal((await add('squat-pass', address, squatter.token)).status, 200);
    const added = await add('first-pass', address.toUpperCase(), owner.token);
    assert.deepEqual(added.data, { recovery_email: address, recovery_email_verified: false });
    assert.equal((await post('recovery/email/verify', {}, owner.token)).code, 'EMAIL_NOT_VERIFIED');

    // Unverified: no reset mail, and the public answer equals the one for an unknown username.
    const ask = (name) => post('recovery/request-reset', { username: name, language: 'en' });
    const [unknown, pending] = [await ask(`none_${tag}`), await ask(username)];
    assert.deepEqual([pending.status, pending.data], [unknown.status, unknown.data]);
    await new Promise((r) => setTimeout(r, 300));
    assert.equal((await mails(address)).filter((entry) => entry.requestType === 'PASSWORD_RESET').length, 0);

    const verifyMail = await waitMail(address, 'VERIFY_EMAIL');
    assert.equal((await toolkit('update', { oobCode: verifyMail.oobCode })).status, 200);
    const verified = await post('recovery/email/verify', {}, owner.token);
    assert.deepEqual(verified.data, { recovery_email: address, recovery_email_verified: true });
    assert.equal((await add('squat-pass', address, squatter.token)).code, 'EMAIL_IN_USE');
    assert.equal((await post('recovery/email/verify', {}, squatter.token)).code, 'EMAIL_NOT_VERIFIED');

    // The Firebase password alone never opens the API.
    const direct = await toolkit('signInWithPassword', { email: address, password: 'first-pass', returnSecureToken: true });
    assert.equal(direct.status, 200);
    assert.equal((await post('bootstrap', {}, direct.data.idToken)).code, 'INVALID_TOKEN');

    // Reset on Firebase's page: the old password stops at once, the new one signs in.
    await ask(username);
    const resetMail = await waitMail(address, 'PASSWORD_RESET');
    assert.equal((await toolkit('resetPassword', { oobCode: resetMail.oobCode, newPassword: 'second-pass' })).status, 200);
    assert.equal((await login(username, 'first-pass')).code, 'INVALID_CREDENTIALS');
    const back = await login(username, 'second-pass');
    assert.equal(back.status, 200, JSON.stringify(back.data));
    assert.equal(back.data.player.id, owner.id);
    assert.equal((await post('logout-all', { password: 'second-pass' }, owner.token)).status, 401);
    const token = await session(back.data.custom_token);

    // A change in the game reaches Firebase, so the password from the email does not come back.
    const changed = await post('change-password', { current_password: 'second-pass', new_password: 'third-pass' }, token);
    assert.equal(changed.status, 200, JSON.stringify(changed.data));
    assert.equal((await login(username, 'second-pass')).code, 'INVALID_CREDENTIALS');
    assert.equal((await login(username, 'third-pass')).status, 200);
    const byCode = await post('recovery/reset-password', { username, recovery_code: owner.code, new_password: 'fourth-pass' });
    assert.equal(byCode.status, 200, JSON.stringify(byCode.data));
    assert.equal((await login(username, 'third-pass')).code, 'INVALID_CREDENTIALS');
    assert.equal((await login(username, 'fourth-pass')).status, 200);

    // Five reset mails an hour per username.
    const capped = [];
    for (let i = 0; i < 5; i += 1) capped.push((await ask(username)).code);
    assert.equal(capped.at(-1), 'RATE_LIMITED');

    const last = await session(byCode.data.custom_token);
    const removed = await post('recovery/email/remove', { password: 'fourth-pass' }, last);
    assert.deepEqual(removed.data, { recovery_email: null, recovery_email_verified: false });
    assert.equal((await login(username, 'fourth-pass')).status, 200);
    assert.notEqual((await toolkit('signInWithPassword', { email: address, password: 'fourth-pass' })).status, 200);

    // Deleting the account deletes the address from Firebase too.
    assert.equal((await add('fourth-pass', address, last)).status, 200);
    const gone = await fetch(`${origin}/api/v1/players/me`, { method: 'DELETE', headers: { authorization: `Bearer ${last}` } });
    assert.equal((await gone.json()).status, 'deleted');
    assert.notEqual((await toolkit('signInWithPassword', { email: address, password: 'fourth-pass' })).status, 200);
  } finally {
    await app.close();
  }
});
