const assert = require('node:assert/strict');
const { test } = require('node:test');
const { PrismaClient } = require('@prisma/client');
const { EconomyService } = require('../dist/economy/economy.module');

const databaseUrl = process.env.OS10_TEST_DATABASE_URL;
const flags = { require() {} };

test('online cosmetics economy grants starter SC once and processes purchases idempotently', {
  skip: !databaseUrl, timeout: 20000,
}, async () => {
  const db = new PrismaClient({ datasourceUrl: databaseUrl });
  const created = [];
  const service = new EconomyService(db, flags);
  async function player() {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const suffix = Array.from({ length: 6 }, () => alphabet[Math.floor(Math.random() * alphabet.length)]).join('');
    const row = await db.player.create({ data: { publicCode: `OS-${suffix}` } });
    created.push(row.id);
    return row.id;
  }
  try {
    assert.equal(await db.cosmeticCatalogItem.count(), 129);
    const first = await player();
    assert.deepEqual(await service.wallet(first), { currency_code: 'SC', balance: 200, revision: 1 });
    assert.equal((await service.wallet(first)).balance, 200, 'starter grant is one time');
    const purchased = await service.purchase(first, { offer_id: 'theme_cyberpunk', expected_catalog_version: 1,
      idempotency_key: 'client-purchase-001' });
    assert.equal(purchased.status, 'SUCCESS');
    assert.equal(purchased.price_sc, 180, 'server catalog sets the price');
    assert.equal(purchased.wallet_balance, 20);
    const replay = await service.purchase(first, { offer_id: 'theme_cyberpunk', expected_catalog_version: 1,
      idempotency_key: 'client-purchase-001' });
    assert.equal(replay.duplicate, true);
    assert.equal((await service.wallet(first)).balance, 20, 'idempotent retry is not charged twice');
    await assert.rejects(() => service.purchase(first, { offer_id: 'theme_gold', expected_catalog_version: 1,
      idempotency_key: 'client-purchase-002' }), { code: 'INSUFFICIENT_FUNDS' });

    const concurrentPlayer = await player();
    await service.wallet(concurrentPlayer);
    const request = { offer_id: 'theme_ocean', expected_catalog_version: 1, idempotency_key: 'concurrent-key-001' };
    const concurrent = await Promise.all([service.purchase(concurrentPlayer, request), service.purchase(concurrentPlayer, request)]);
    assert.deepEqual(concurrent.map((result) => result.status), ['SUCCESS', 'SUCCESS']);
    assert.equal(concurrent.filter((result) => result.duplicate).length, 1);
    assert.equal((await service.wallet(concurrentPlayer)).balance, 20, 'concurrent identical requests spend once');

    const second = await player();
    await service.wallet(second);
    await db.currencyWallet.update({ where: { playerId: second }, data: { balance: 5000 } });
    await db.cosmeticEntitlement.create({ data: { playerId: second, cosmeticId: 'theme_cyberpunk',
      acquisitionSource: 'fixture', ownershipScope: 'SERVER_CONFIRMED' } });
    const partial = await service.purchase(second, { offer_id: 'CYBER_COLLECTION', expected_catalog_version: 1,
      idempotency_key: 'bundle-purchase-001' });
    assert.equal(partial.status, 'SUCCESS');
    assert.equal(partial.price_sc, 3850, 'owned bundle items are omitted from the partial price');
    const theme = await db.cosmeticEntitlement.findUnique({ where: { playerId_cosmeticId: { playerId: second, cosmeticId: 'theme_cyberpunk' } } });
    assert.equal(theme?.acquisitionSource, 'fixture', 'partial purchase preserves original ownership');
    const after = await service.wallet(second);
    assert.equal(after.balance, 1150);
    await assert.rejects(() => service.purchase(second, { offer_id: 'theme_cyberpunk', expected_catalog_version: 1,
      idempotency_key: 'already-owned-01' }), { code: 'ALREADY_OWNED' });
    assert.equal((await service.transactions(second)).transactions.length, 2);
  } finally {
    await db.player.deleteMany({ where: { id: { in: created } } });
    await db.$disconnect();
  }
});
