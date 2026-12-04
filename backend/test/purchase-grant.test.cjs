const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHmac } = require('node:crypto');
const { canonicalGrantPayload, PurchaseGrantService } = require('../dist/monetization/purchase-grant.service');
const { PURCHASE_PRODUCTS } = require('../dist/monetization/product-registry');

test('product registry maps SC packs and premium entitlements', () => {
  assert.equal(PURCHASE_PRODUCTS.onesecond_coins_500.coinAmount, 500);
  assert.equal(PURCHASE_PRODUCTS.onesecond_coins_10000.coinAmount, 10000);
  assert.deepEqual(PURCHASE_PRODUCTS.onesecond_remove_ads.entitlementIds, ['entitlement_remove_ads']);
  assert.ok(PURCHASE_PRODUCTS.onesecond_supporter_pack.entitlementIds.includes('entitlement_remove_ads'));
});

test('grant HMAC rejects missing secret and bad signatures', async () => {
  const service = new PurchaseGrantService({}, { require() {}, purchaseGrantSecret: '' });
  await assert.rejects(() => service.grant('abcd', {
    transactionId: '11111111-1111-1111-1111-111111111111',
    applicationId: 'app_onesecond',
    playerId: 'firebase-uid',
    productId: 'onesecond_coins_500',
    productType: 'CONSUMABLE',
    entitlementIds: [],
    coinAmount: 500,
    quantity: 1,
    platform: 'android',
    externalTransactionId: 'GPA.1',
    idempotencyKey: 'grant:11111111-1111-1111-1111-111111111111',
  }), { code: 'GRANT_SECRET_MISSING' });

  const secured = new PurchaseGrantService({}, { require() {}, purchaseGrantSecret: 'secret' });
  const body = {
    transactionId: '11111111-1111-1111-1111-111111111111',
    applicationId: 'app_onesecond',
    playerId: 'firebase-uid',
    productId: 'onesecond_coins_500',
    productType: 'CONSUMABLE',
    entitlementIds: [],
    coinAmount: 500,
    quantity: 1,
    platform: 'android',
    externalTransactionId: 'GPA.1',
    idempotencyKey: 'grant:11111111-1111-1111-1111-111111111111',
  };
  await assert.rejects(() => secured.grant('00'.repeat(32), body), { code: 'GRANT_SIGNATURE_INVALID' });
  const good = createHmac('sha256', 'secret').update(canonicalGrantPayload(body)).digest('hex');
  // Fails later on missing player DB, but signature path is accepted first.
  await assert.rejects(() => secured.grant(good, body), (error) => error.code !== 'GRANT_SIGNATURE_INVALID');
});

test('canonical grant payload preserves MZG key order', () => {
  const payload = canonicalGrantPayload({
    transactionId: 't',
    applicationId: 'app_onesecond',
    playerId: 'p',
    productId: 'onesecond_coins_500',
    productType: 'CONSUMABLE',
    entitlementIds: [],
    coinAmount: 500,
    quantity: 1,
    platform: 'android',
    externalTransactionId: 'GPA',
    idempotencyKey: 'grant:t',
  });
  assert.equal(payload.indexOf('"transactionId"'), 1);
  assert.ok(payload.indexOf('"idempotencyKey"') > payload.indexOf('"externalTransactionId"'));
});
