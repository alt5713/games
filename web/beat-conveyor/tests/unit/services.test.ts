import { describe, expect, it } from 'vitest';
import { defaultSave, memoryStorage } from '../../src/core/save';
import { createAdProvider, MockAdProvider, readAdConfig } from '../../src/services/ads';
import { grantPurchase, MockPurchaseProvider, NO_ADS_PACK_ID, priceLabel, PRODUCTS } from '../../src/services/purchases';

describe('ad config', () => {
  it('reads VITE_AD_* env and defaults to mock', () => {
    expect(readAdConfig({})).toEqual({ provider: 'mock', appId: '', interstitialId: '', rewardedId: '' });
    expect(readAdConfig({ VITE_AD_PROVIDER: 'admob', VITE_AD_REWARDED_ID: ' r-1 ' })).toMatchObject({ provider: 'admob', rewardedId: 'r-1' });
  });
  it('unknown providers are unavailable until integrated', async () => {
    const warn = console.warn;
    console.warn = () => undefined;
    const p = createAdProvider(readAdConfig({ VITE_AD_PROVIDER: 'other' }), async () => true);
    console.warn = warn;
    expect(p.isReady('rewarded')).toBe(false);
    expect((await p.showRewarded('rewarded_continue')).rewarded).toBe(false);
  });
});

describe('MockAdProvider', () => {
  it('rewards only completed rewarded ads and logs placements', async () => {
    let complete = true;
    const ads = new MockAdProvider(async () => complete);
    expect(await ads.showRewarded('rewarded_booster')).toEqual({ shown: true, rewarded: true });
    complete = false;
    expect((await ads.showRewarded('rewarded_continue')).rewarded).toBe(false);
    expect((await ads.showInterstitial('interstitial_level_end')).shown).toBe(true);
    expect(ads.log.map((l) => l.placement)).toEqual(['rewarded_booster', 'rewarded_continue', 'interstitial_level_end']);
    const off = new MockAdProvider(async () => true, false);
    expect((await off.showRewarded('rewarded_booster')).error).toBe('unavailable');
  });
});

describe('purchases', () => {
  it('sells exactly one non-consumable product with sample prices', () => {
    expect(PRODUCTS).toHaveLength(1);
    expect(PRODUCTS[0].consumable).toBe(false);
    expect(priceLabel(PRODUCTS[0], 'ko')).toBe('₩4,400');
    expect(priceLabel(PRODUCTS[0], 'en')).toBe('US$2.99');
  });
  it('grants remove-ads + boosters + stars once', () => {
    const s = defaultSave();
    const stars = s.stars;
    expect(grantPurchase(s, NO_ADS_PACK_ID)).toBe(true);
    expect(s.ads.removed).toBe(true);
    expect(s.boosters.remix).toBe(6);
    expect(s.stars).toBe(stars + 300);
    expect(grantPurchase(s, NO_ADS_PACK_ID)).toBe(false);
    expect(grantPurchase(s, 'nope')).toBe(false);
  });
  it('mock purchase flow: cancel, buy, already owned, restore', async () => {
    const st = memoryStorage();
    let approve = false;
    const iap = new MockPurchaseProvider(st, async () => approve);
    expect((await iap.purchase(NO_ADS_PACK_ID)).error).toBe('cancelled');
    approve = true;
    expect((await iap.purchase(NO_ADS_PACK_ID)).ok).toBe(true);
    expect((await iap.purchase(NO_ADS_PACK_ID)).error).toBe('already_owned');
    expect(await new MockPurchaseProvider(st, async () => false).restore()).toEqual([NO_ADS_PACK_ID]);
  });
});
