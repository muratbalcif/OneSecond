const { test } = require('node:test');
const assert = require('node:assert/strict');
const { generateKeyPairSync, createSign } = require('node:crypto');
const {
  parseSsvQuery, verifySsvSignature, parseRewardCustomData, AdMobKeyCache, AD_REWARD_RULES, CURRENCY_REWARDS_PER_DAY,
} = require('../dist/monetization/admob-ssv');
const { MonetizationService } = require('../dist/monetization/monetization.module');

const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
const PEM = publicKey.export({ type: 'spki', format: 'pem' });
const PLAYER = '11111111-2222-4333-8444-555555555555';
const NOW = new Date('2026-12-06T12:00:00Z');

function signedQuery({ user = PLAYER, data = 'v1|shop_bonus|ad_123456_abcdef01', tx = 'tx0001', keyId = '42',
  timestamp = NOW.getTime(), adUnit = '1905581670' } = {}) {
  const message = `ad_network=5450213213286189855&ad_unit=${adUnit}&custom_data=${encodeURIComponent(data)}`
    + `&reward_amount=1&reward_item=SC&timestamp=${timestamp}&transaction_id=${tx}&user_id=${user}`;
  const signer = createSign('SHA256');
  signer.update(message);
  const signature = signer.sign(privateKey).toString('base64url');
  return `${message}&signature=${signature}&key_id=${keyId}`;
}

function fakeDb() {
  const state = { grants: [], ledger: [], wallet: new Map() };
  const db = {
    state,
    player: { findFirst: async ({ where }) => (where.id === PLAYER ? { id: PLAYER } : null) },
    currencyWallet: {
      upsert: async ({ where }) => { if (!state.wallet.has(where.playerId)) state.wallet.set(where.playerId, { balance: 0, revision: 0 }); },
      update: async ({ where, data }) => {
        const wallet = state.wallet.get(where.playerId);
        wallet.balance += data.balance.increment; wallet.revision += data.revision.increment;
      },
      findUnique: async ({ where }) => state.wallet.get(where.playerId) ?? null,
    },
    rewardedAdGrant: {
      findFirst: async ({ where }) => state.grants.find((grant) => (where.OR
        ? where.OR.some((clause) => Object.entries(clause).every(([key, value]) => grant[key] === value))
        : Object.entries(where).every(([key, value]) => grant[key] === value))) ?? null,
      findUnique: async ({ where }) => state.grants.find((grant) => grant.requestId === where.requestId) ?? null,
      groupBy: async ({ where }) => {
        const rows = new Map();
        for (const grant of state.grants) {
          if (grant.playerId !== where.playerId || grant.status !== where.status || grant.createdAt < where.createdAt.gte) continue;
          rows.set(grant.rewardType, (rows.get(grant.rewardType) ?? 0) + 1);
        }
        return [...rows].map(([rewardType, count]) => ({ rewardType, _count: { _all: count } }));
      },
      create: async ({ data }) => { state.grants.push({ ...data, createdAt: data.grantedAt ?? NOW }); },
    },
    currencyTransaction: { create: async ({ data }) => { state.ledger.push(data); } },
    $queryRaw: async () => [],
    $transaction: async (run) => run(db),
  };
  return db;
}

function service(db = fakeDb(), adsPolicy = {}) {
  const config = { require() {}, adMobRewardedAdUnits: [] };
  const live = { current: () => ({ version: 1, payload: adsPolicy }) };
  const monetization = new MonetizationService(db, config, live);
  monetization.adMobKeys = new AdMobKeyCache(async () => ({ keys: [{ keyId: 42, pem: PEM }] }));
  return { monetization, db };
}

test('SSV query is split at &signature= and the signature verifies with the P-256 key', () => {
  const callback = parseSsvQuery(signedQuery());
  assert.equal(callback.keyId, '42');
  assert.equal(callback.userId, PLAYER);
  assert.ok(callback.message.endsWith(`user_id=${PLAYER}`));
  assert.equal(verifySsvSignature(callback.message, callback.signature, PEM), true);
  assert.equal(verifySsvSignature(callback.message.replace('tx0001', 'tx0002'), callback.signature, PEM), false);
  assert.throws(() => parseSsvQuery('ad_unit=1&user_id=x'), /signature/);
});

test('custom data carries a known reward type and request id; payouts are server-side', () => {
  assert.deepEqual(parseRewardCustomData('v1|daily_bonus|ad_99_ffff0000'), { rewardType: 'daily_bonus', requestId: 'ad_99_ffff0000' });
  assert.throws(() => parseRewardCustomData('v1|mega_bonus|ad_99_ffff0000'), /not recognised/);
  assert.throws(() => parseRewardCustomData('shop_bonus'), /not recognised/);
  assert.equal(AD_REWARD_RULES.shop_bonus.amount, 25);
  assert.equal(AD_REWARD_RULES.daily_bonus.amount, 50);
  assert.equal(CURRENCY_REWARDS_PER_DAY, 5);
});

test('key cache refreshes once for an unknown key id (rotation)', async () => {
  let calls = 0;
  let clock = 0;
  const cache = new AdMobKeyCache(async () => { calls += 1; return { keys: [{ keyId: calls === 1 ? 1 : 2, pem: 'p' + calls }] }; },
    86_400_000, () => clock);
  clock = 120_000;
  assert.equal(await cache.key('1'), 'p1');
  clock = 300_000;
  assert.equal(await cache.key('2'), 'p2');
  assert.equal(calls, 2);
});

test('verified SSV grants 25 SC once; replays and duplicate callbacks are idempotent', async () => {
  const { monetization, db } = service();
  const first = await monetization.acceptAdMobSsv(signedQuery(), NOW);
  assert.equal(first.status, 'GRANTED');
  assert.equal(db.state.wallet.get(PLAYER).balance, 25);
  const replay = await monetization.acceptAdMobSsv(signedQuery(), NOW);
  assert.equal(replay.duplicate, true);
  assert.equal(db.state.wallet.get(PLAYER).balance, 25);
  await assert.rejects(monetization.acceptAdMobSsv(signedQuery({ tx: 'tx0001', data: 'v1|shop_bonus|ad_other_00000001' }), NOW),
    /already bound/);
  assert.equal(db.state.ledger.length, 1);
  assert.equal(db.state.ledger[0].id, 'ad:ad_123456_abcdef01');
});

test('tampered, expired or wrong-key callbacks never grant', async () => {
  const { monetization, db } = service();
  const tampered = signedQuery().replace('shop_bonus', 'daily_bonus');
  await assert.rejects(monetization.acceptAdMobSsv(tampered, NOW), /invalid/);
  await assert.rejects(monetization.acceptAdMobSsv(signedQuery({ keyId: '7' }), NOW), /not known/);
  await assert.rejects(monetization.acceptAdMobSsv(signedQuery({ timestamp: NOW.getTime() - 4 * 86_400_000 }), NOW), /too old/);
  await assert.rejects(monetization.acceptAdMobSsv(signedQuery({ user: 'not-a-uuid' }), NOW), /user id/);
  assert.equal(db.state.wallet.get(PLAYER), undefined);
});

test('daily bonus once a day and a combined cap of 5 currency rewards', async () => {
  const { monetization, db } = service();
  let n = 0;
  const call = (type) => {
    n += 1;
    return monetization.acceptAdMobSsv(signedQuery({ tx: `tx${n}`, data: `v1|${type}|ad_req_${String(n).padStart(6, '0')}` }), NOW);
  };
  assert.equal((await call('daily_bonus')).status, 'GRANTED');
  assert.equal((await call('daily_bonus')).status, 'LIMIT_REACHED');
  for (let i = 0; i < 4; i += 1) assert.equal((await call('shop_bonus')).status, 'GRANTED');
  assert.equal((await call('shop_bonus')).status, 'LIMIT_REACHED');
  assert.equal(db.state.wallet.get(PLAYER).balance, 50 + 4 * 25);
});

test('reward status is PENDING until the callback, then reports the grant', async () => {
  const { monetization } = service();
  monetization.config.require = () => {};
  assert.equal((await monetization.rewardStatus(PLAYER, 'ad_123456_abcdef01')).status, 'PENDING');
  await monetization.acceptAdMobSsv(signedQuery(), NOW);
  const status = await monetization.rewardStatus(PLAYER, 'ad_123456_abcdef01');
  assert.equal(status.status, 'GRANTED');
  assert.equal(status.wallet_balance, 25);
});

test('OS-43E.1: a published policy lowers (never raises) the payout; ledger and wallet agree', async () => {
  const lowered = service(fakeDb(), { rewarded_amounts: { shop_bonus: 10 } });
  assert.equal((await lowered.monetization.acceptAdMobSsv(signedQuery(), NOW)).status, 'GRANTED');
  assert.equal(lowered.db.state.wallet.get(PLAYER).balance, 10);
  assert.equal(lowered.db.state.ledger[0].amount, 10);
  assert.equal(lowered.db.state.grants[0].rewardAmount, 10);
  const raised = service(fakeDb(), { rewarded_amounts: { shop_bonus: 9999 } });
  await raised.monetization.acceptAdMobSsv(signedQuery(), NOW);
  assert.equal(raised.db.state.wallet.get(PLAYER).balance, 25);
});

test('OS-43E.1: rejected callbacks are counted by code without player data; a failed write changes nothing', async () => {
  const db = fakeDb();
  const rejections = [];
  db.adSsvRejection = { create: async ({ data }) => { rejections.push(data); }, deleteMany: async () => ({ count: 0 }) };
  const { monetization } = service(db);
  await assert.rejects(monetization.acceptAdMobSsv(signedQuery().replace('shop_bonus', 'daily_bonus'), NOW), /invalid/);
  await assert.rejects(monetization.acceptAdMobSsv(signedQuery({ user: 'not-a-uuid' }), NOW), /user id/);
  assert.deepEqual(rejections.map((row) => row.code), ['SSV_INVALID_SIGNATURE', 'SSV_INVALID_USER']);
  assert.deepEqual(Object.keys(rejections[0]).sort(), ['adUnit', 'code']);
  assert.equal(rejections[0].adUnit, '1905581670');
  db.adSsvRejection.create = async () => { throw new Error('db down'); };
  await assert.rejects(monetization.acceptAdMobSsv(signedQuery({ keyId: '7' }), NOW), /not known/);
});
