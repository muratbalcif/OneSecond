const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomBytes, randomUUID } = require('node:crypto');

const dbUrl = process.env.OS10_TEST_DATABASE_URL;
const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
let counter = Math.floor(Math.random() * (32 ** 6 - 2e6));
function nextCode() {
  counter += 1;
  let n = counter;
  let out = '';
  for (let i = 0; i < 6; i += 1) { out = ALPHABET[n % 32] + out; n = Math.floor(n / 32); }
  return `OS-${out}`;
}
const tag = randomBytes(3).toString('hex');
const FORBIDDEN = /email|firebase|uid|password|recovery|tokenVersion/i;

/** Every public player object in a payload must carry a real name, never null/undefined/empty. */
function assertNamed(dto, expected) {
  assert.ok(dto, 'player object missing');
  assert.equal(typeof dto.display_name, 'string');
  assert.ok(dto.display_name.length > 0);
  assert.notEqual(dto.display_name, 'null');
  if (expected) assert.equal(dto.display_name, expected);
  assert.doesNotMatch(JSON.stringify(Object.keys(dto)), FORBIDDEN);
}

test('OS-44 friends, username search and duel identity over HTTP', { skip: !dbUrl, timeout: 120_000 }, async (t) => {
  Object.assign(process.env, {
    NODE_ENV: 'test', FEATURE_ONLINE_AUTH: 'true', FEATURE_USERNAME_AUTH: 'true', FEATURE_GUEST_ACCOUNT_UPGRADE: 'true',
    FEATURE_FRIENDS: 'true', FEATURE_DUELS: 'true', FEATURE_RANKED_PLAY: 'true', FEATURE_SOFT_CURRENCY: 'true',
    FIREBASE_PROJECT_ID: 'os44-local-test', RATE_LIMIT_ENABLED: 'false',
    COMPETITIVE_TICKET_SIGNING_KEY: randomBytes(32).toString('hex'),
  });
  // Test-only token stand-in: "Bearer <provider>.<uid>". No Firebase project is contacted.
  const { FirebaseService } = require('../dist/auth/firebase.service');
  FirebaseService.prototype.verify = async (header) => {
    const [provider, uid] = String(header ?? '').replace(/^Bearer /, '').split('.');
    if (!uid) { const { ApiError } = require('../dist/common/http'); throw new ApiError(401, 'AUTH_REQUIRED', 'test'); }
    return { uid, firebase: { sign_in_provider: provider } };
  };
  FirebaseService.prototype.createCustomToken = async (uid) => `custom.${uid}`;

  const { createApi } = require('../dist/main');
  const { DuelsService } = require('../dist/social/duels.service');
  const { PrismaService } = require('../dist/common/prisma.service');
  const app = await createApi();
  await app.listen(0, '127.0.0.1');
  const base = `${await app.getUrl()}/api/v1`;
  const db = app.get(PrismaService);
  const duels = app.get(DuelsService);

  async function api(who, method, route, body) {
    const res = await fetch(base + route, {
      method,
      headers: { authorization: `Bearer ${who.provider}.${who.uid}`, ...(body ? { 'content-type': 'application/json' } : {}) },
      ...(body ? { body: JSON.stringify(body) } : {}),
    });
    const text = await res.text();
    return { status: res.status, body: text ? JSON.parse(text) : null };
  }
  /** Username account seeded the way register leaves it, deliberately WITHOUT a profile row (legacy shape). */
  async function account(username, { profile = false, credential = true } = {}) {
    const uid = `os44-${tag}-${username}`;
    const player = await db.player.create({
      data: {
        publicCode: nextCode(), identity: { create: { firebaseUid: uid } },
        ...(profile ? { profile: { create: {} } } : {}),
        ...(credential ? { credential: { create: {
          username, normalizedUsername: username.toLowerCase(), passwordHash: 'x', recoveryCodeHash: 'x',
        } } } : {}),
      },
    });
    return { id: player.id, code: player.publicCode, uid, username, provider: credential ? 'custom' : 'anonymous' };
  }

  const A = await account(`Alpha_${tag}`);
  const B = await account(`beta_${tag}`, { profile: true });
  try {
    await t.test('bootstrap backfills a missing profile without changing identity', async () => {
      const boot = await api(A, 'POST', '/auth/bootstrap');
      assert.equal(boot.status, 200);
      const row = await db.player.findUnique({ where: { id: A.id }, include: { profile: true } });
      assert.ok(row.profile);
      assert.equal(row.publicCode, A.code);
      const me = await api(A, 'GET', '/friends/me/code');
      assert.equal(me.body.public_code ?? me.body.publicCode, A.code);
      assert.equal(me.body.username, A.username);
    });

    await t.test('username search is case-insensitive exact and returns the public DTO', async () => {
      for (const q of [B.username.toUpperCase(), `@${B.username}`, B.username]) {
        const res = await api(A, 'GET', `/friends/search?q=${encodeURIComponent(q)}`);
        assert.equal(res.status, 200, q);
        assert.equal(res.body.items.length, 1, q);
        const hit = res.body.items[0];
        assert.equal(hit.id, B.id);
        assert.equal(hit.username, B.username);
        assertNamed(hit, B.username);
        assert.equal(hit.friendship_status, 'NONE');
        assert.ok('level' in hit && 'league' in hit && 'avatar_id' in hit);
      }
      assert.equal((await api(A, 'GET', `/friends/search?q=${encodeURIComponent('@' + A.username)}`)).body.self, true);
      const partial = await api(A, 'GET', `/friends/search?q=${encodeURIComponent(B.username.slice(0, -1))}`);
      assert.equal(partial.body.items.length, 0, 'prefix must not match (exact search)');
      assert.equal(partial.body.not_found, true);
    });

    await t.test('friend code search accepts every spelling and pasted share text', async () => {
      const body = B.code.slice(3);
      for (const q of [B.code, B.code.toLowerCase(), `os ${body.toLowerCase()}`, `OS${body}`, body, `Play with me! Code: ${B.code} https://x.y`]) {
        const res = await api(A, 'GET', `/friends/search?q=${encodeURIComponent(q)}`);
        assert.equal(res.body.items[0]?.id, B.id, q);
        assert.equal(res.body.query_kind !== undefined, true);
      }
      const self = await api(A, 'GET', `/friends/search?q=${encodeURIComponent(A.code)}`);
      assert.equal(self.body.items.length, 0);
      assert.equal(self.body.self, true);
      const selfAdd = await api(A, 'POST', '/friends/requests', { player_id: A.id });
      assert.ok(selfAdd.status >= 400 && selfAdd.status < 500);
    });

    let requestId;
    await t.test('request lifecycle: send, dedupe under concurrency, incoming/outgoing, accept', async () => {
      const sends = await Promise.all(Array.from({ length: 5 }, () => api(A, 'POST', '/friends/requests', { player_id: B.id })));
      assert.ok(sends.every((r) => r.status === 200 || r.status === 201), JSON.stringify(sends.map((r) => r.body)));
      const ids = new Set(sends.map((r) => r.body.id));
      assert.equal(ids.size, 1);
      requestId = [...ids][0];
      assert.equal(await db.friendRequest.count({ where: { pairKey: { contains: A.id }, state: 'PENDING' } }), 1);

      const out = await api(A, 'GET', '/friends/requests/outgoing');
      const outItem = out.body.items.find((i) => i.request_id === requestId);
      assertNamed(outItem.player, B.username);
      const inc = await api(B, 'GET', '/friends/requests/incoming');
      const incItem = inc.body.items.find((i) => i.request_id === requestId);
      assertNamed(incItem.player, A.username);

      const fromA = await api(A, 'GET', `/friends/search?q=${B.username}`);
      assert.equal(fromA.body.items[0].friendship_status, 'PENDING_OUTGOING');
      const fromB = await api(B, 'GET', `/friends/search?q=${A.username}`);
      assert.equal(fromB.body.items[0].friendship_status, 'PENDING_INCOMING');
      assert.equal(fromB.body.items[0].request_id, requestId);

      const accepted = await api(B, 'POST', `/friends/requests/${requestId}/accept`);
      assert.ok(accepted.status < 300, JSON.stringify(accepted.body));
      const again = await api(A, 'POST', '/friends/requests', { player_id: B.id });
      assert.equal(again.body.error.code, 'ALREADY_FRIENDS');

      const aFriends = await api(A, 'GET', '/friends');
      assertNamed(aFriends.body.items.find((f) => f.id === B.id), B.username);
      const bFriends = await api(B, 'GET', '/friends');
      assertNamed(bFriends.body.items.find((f) => f.id === A.id), A.username);
      assert.equal((await api(A, 'GET', `/friends/search?q=${B.username}`)).body.items[0].friendship_status, 'FRIENDS');
    });

    await t.test('cross request auto-accepts instead of creating a second request', async () => {
      const C = await account(`gamma_${tag}`, { profile: true });
      const D = await account(`delta_${tag}`, { profile: true });
      const first = await api(C, 'POST', '/friends/requests', { username: D.username.toUpperCase() });
      assert.ok(first.status < 300, JSON.stringify(first.body));
      const cross = await api(D, 'POST', '/friends/requests', { public_code: C.code.toLowerCase() });
      assert.ok(cross.status < 300, JSON.stringify(cross.body));
      const low = C.id < D.id ? C.id : D.id;
      const high = C.id < D.id ? D.id : C.id;
      assert.ok(await db.friendship.findUnique({ where: { lowId_highId: { lowId: low, highId: high } } }));
    });

    await t.test('duel: invite by player id, names everywhere, complete and read result', async () => {
      const invite = await api(A, 'POST', '/duels/invite', { player_id: B.id });
      assert.ok(invite.status < 300, JSON.stringify(invite.body));
      const duelId = invite.body.id;
      assertNamed(invite.body.opponent, B.username);

      const incoming = await api(B, 'GET', '/duels/incoming');
      assertNamed(incoming.body.items.find((d) => d.id === duelId).opponent, A.username);
      assert.ok((await api(B, 'POST', `/duels/${duelId}/accept`)).status < 300);
      const startA = await api(A, 'POST', `/duels/${duelId}/start`);
      const startB = await api(B, 'POST', `/duels/${duelId}/start`);
      assert.ok(startA.status < 300 && startB.status < 300, JSON.stringify([startA.body, startB.body]));

      // Settlement is the path CompetitionService takes after it verifies a duel run.
      const stats = { correct: 10, incorrect: 1, timeouts: 0, average_reaction_ms: 400, reaction_sum_ms: 4000, reaction_samples: 10 };
      await db.$transaction((tx) => duels.recordAcceptedRun(tx, A.id, duelId, String(startA.body.run_id), 900, stats));
      const waiting = await api(A, 'GET', `/duels/${duelId}`);
      assert.equal(waiting.body.state, 'WAITING_FOR_OPPONENT');
      assertNamed(waiting.body.opponent, B.username);
      assert.equal(waiting.body.own_score, 900);
      assert.equal(waiting.body.opponent_pending, true);
      assert.ok(waiting.body.opponent_score == null && waiting.body.opponent_stats == null && waiting.body.outcome == null);
      await db.$transaction((tx) => duels.recordAcceptedRun(tx, B.id, duelId, String(startB.body.run_id), 700, stats));
      await duels.resolveIfReady(duelId);

      const resultA = await api(A, 'GET', `/duels/${duelId}/result`);
      assert.equal(resultA.status, 200);
      assert.equal(resultA.body.winner_id, A.id);
      assertNamed(resultA.body.opponent, B.username);
      const resultB = await api(B, 'GET', `/duels/${duelId}/result`);
      assertNamed(resultB.body.opponent, A.username);
      // The result screen polls GET /duels/:id: reading or resolving again must not pay twice.
      const paid = () => db.currencyTransaction.count({ where: { id: { startsWith: `duel:${duelId}:` } } });
      const before = await paid();
      const first = await api(A, 'GET', `/duels/${duelId}`);
      await Promise.all([1, 2, 3].map(() => api(A, 'GET', `/duels/${duelId}`)));
      await duels.resolveIfReady(duelId);
      const again = await api(A, 'GET', `/duels/${duelId}`);
      assert.equal(first.body.state, 'COMPLETED');
      assert.equal(first.body.opponent_score, 700);
      assert.ok(before > 0 && first.body.rewards.total_sc > 0);
      assert.deepEqual([await paid(), again.body.rewards], [before, first.body.rewards]);
      const history = await api(B, 'GET', '/duels/history');
      assertNamed(history.body.items.find((d) => d.id === duelId).opponent, A.username);

      const rematch = await api(B, 'POST', `/duels/${duelId}/rematch`);
      assert.ok(rematch.status < 300, JSON.stringify(rematch.body));
      assertNamed(rematch.body.opponent, A.username);
    });

    await t.test('upgraded guest keeps id, code and becomes findable by username', async () => {
      const G = await account(`guest_${tag}`, { credential: false });
      assert.equal((await api(G, 'POST', '/auth/bootstrap')).status, 200);
      const handle = `Upgr_${tag}`;
      const up = await api(G, 'POST', '/auth/guest-upgrade', { username: handle, password: 'correct-horse-9' });
      assert.equal(up.status, 200, JSON.stringify(up.body));
      const found = await api(A, 'GET', `/friends/search?q=${handle.toLowerCase()}`);
      assert.equal(found.body.items[0]?.id, G.id);
      assert.equal(found.body.items[0].public_code, G.code);
      assertNamed(found.body.items[0], handle);
    });

    await t.test('blocked and private players are not discoverable', async () => {
      const E = await account(`eps_${tag}`, { profile: true });
      const P = await account(`priv_${tag}`, { profile: true });
      assert.ok((await api(E, 'POST', '/friends/block', { player_id: A.id })).status < 300);
      assert.equal((await api(A, 'GET', `/friends/search?q=${E.username}`)).body.items.length, 0);
      assert.equal((await api(E, 'GET', `/friends/search?q=${A.username}`)).body.items.length, 0);
      const blockedSend = await api(A, 'POST', '/friends/requests', { player_id: E.id });
      assert.ok(blockedSend.status >= 400);
      assert.ok((await api(E, 'DELETE', `/friends/block/${A.id}`)).status < 300);
      assert.equal((await api(A, 'GET', `/friends/search?q=${E.username}`)).body.items.length, 1);

      await db.playerProfile.update({ where: { playerId: P.id }, data: { publicProfile: false } });
      assert.equal((await api(A, 'GET', `/friends/search?q=${P.username}`)).body.items.length, 0);
    });
  } finally {
    await app.close();
  }
});
