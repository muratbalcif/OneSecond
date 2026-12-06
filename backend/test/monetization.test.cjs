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

test('reward and AdMob SSV handlers require independently enabled verifiers', async () => {
  const config = { require(feature) { throw Object.assign(new Error('disabled'), { feature }); } };
  const service = new MonetizationService({}, config);
  assert.throws(() => service.startReward('player', {}), { feature: 'FEATURE_REWARDED_ADS' });
  await assert.rejects(service.acceptAdMobSsv(''), { feature: 'FEATURE_ADMOB_SSV' });
  await assert.rejects(service.rewardStatus('player', 'ad_123456_abcdef01'), { feature: 'FEATURE_REWARDED_ADS' });
});

test('store verification requires platform evidence and still fails closed without publisher credentials', () => {
  const enabled = new MonetizationService({}, { require() {} });
  assert.throws(() => enabled.verifyPurchase('player', { platform: 'android', product_id: 'onesecond_remove_ads', transaction_id: 'tx' }),
    { code: 'STORE_EVIDENCE_REQUIRED' });
  assert.throws(() => enabled.verifyPurchase('player', { platform: 'ios', product_id: 'onesecond_remove_ads', transaction_id: 'tx' }),
    { code: 'STORE_EVIDENCE_REQUIRED' });
  assert.throws(() => enabled.verifyPurchase('player', {
    platform: 'android', purchase_token: 'ephemeral-token', transaction_id: 'tx-1', product_id: 'onesecond_remove_ads',
  }), { code: 'STORE_VERIFIER_MOVED' });
});
