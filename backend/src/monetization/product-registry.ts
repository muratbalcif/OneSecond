/** Server-side IAP registry. Coin amounts are never taken from the client. */

export type ProductGrantSpec = {
  productType: 'NON_CONSUMABLE' | 'CONSUMABLE';
  coinAmount: number;
  entitlementIds: string[];
};

export const PURCHASE_PRODUCTS: Readonly<Record<string, ProductGrantSpec>> = Object.freeze({
  onesecond_remove_ads: {
    productType: 'NON_CONSUMABLE',
    coinAmount: 0,
    entitlementIds: ['entitlement_remove_ads'],
  },
  onesecond_premium_themes: {
    productType: 'NON_CONSUMABLE',
    coinAmount: 0,
    entitlementIds: ['entitlement_premium_themes'],
  },
  onesecond_premium_cosmetics: {
    productType: 'NON_CONSUMABLE',
    coinAmount: 0,
    entitlementIds: ['entitlement_premium_cosmetics'],
  },
  onesecond_supporter_pack: {
    productType: 'NON_CONSUMABLE',
    coinAmount: 0,
    entitlementIds: ['entitlement_remove_ads', 'frame_supporter', 'title_supporter'],
  },
  onesecond_coins_500: { productType: 'CONSUMABLE', coinAmount: 500, entitlementIds: [] },
  onesecond_coins_1500: { productType: 'CONSUMABLE', coinAmount: 1500, entitlementIds: [] },
  onesecond_coins_4000: { productType: 'CONSUMABLE', coinAmount: 4000, entitlementIds: [] },
  onesecond_coins_10000: { productType: 'CONSUMABLE', coinAmount: 10000, entitlementIds: [] },
});
