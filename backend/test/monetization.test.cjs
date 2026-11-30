const { test } = require('node:test');
const assert = require('node:assert/strict');
const { MonetizationService } = require('../dist/monetization/monetization.module');

test('store endpoints remain fail-closed until purchase verification is explicitly enabled', async () => {
  const config = { require(feature) { throw Object.assign(new Error('disabled'), { feature }); } };
  const service = new MonetizationService({}, config);
  assert.throws(() => service.verifyPurchase('player', {}), { feature: 'FEATURE_PURCHASE_VERIFICATION' });
  await assert.rejects(() => service.entitlements('player'), { feature: 'FEATURE_PURCHASE_VERIFICATION' });
  await assert.rejects(() => service.products(), { feature: 'FEATURE_MONETIZATION_PRODUCTS' });
});

test('reward and AdMob SSV handlers require independently enabled verifiers', () => {
  const config = { require(feature) { throw Object.assign(new Error('disabled'), { feature }); } };
  const service = new MonetizationService({}, config);
  assert.throws(() => service.startReward('player', {}), { feature: 'FEATURE_REWARDED_ADS' });
  assert.throws(() => service.acceptAdMobSsv({}), { feature: 'FEATURE_ADMOB_SSV' });
});
