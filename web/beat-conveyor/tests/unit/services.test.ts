import { describe, expect, it } from 'vitest';
import { defaultSave, memoryStorage } from '../../src/core/save';
import { createAdProvider, MockAdProvider, readAdConfig } from '../../src/services/ads';
import { grantPurchase, LEGACY_NO_ADS_PACK_ID, MockPurchaseProvider, ownedSkins, priceLabel, PRODUCTS, REMOVE_ADS_ID, SKIN_STARS_ID } from '../../src/services/purchases';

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
  it('sells only one-time products: remove-ads + 2 cosmetic skin packs, with sample prices', () => {
    expect(PRODUCTS.map((p) => p.kind)).toEqual(['remove_ads', 'skin_pack', 'skin_pack']);
    expect(PRODUCTS.every((p) => p.consumable === false)).toBe(true);
    expect(priceLabel(PRODUCTS[0], 'ko')).toBe('₩3,300');
    expect(priceLabel(PRODUCTS[0], 'en')).toBe('US$1.99');
  });

  it('remove-ads grants only ad removal; skins only unlock cosmetics (no stars/boosters = no pay-to-win)', () => {
    const s = defaultSave();
    const before = structuredClone(s);
    expect(grantPurchase(s, REMOVE_ADS_ID)).toBe(true);
    expect(s.ads.removed).toBe(true);
    expect(s.stars).toBe(before.stars);
    expect(s.boosters).toEqual(before.boosters);
    expect(grantPurchase(s, REMOVE_ADS_ID)).toBe(false);
    expect(ownedSkins(s)).toEqual(['classic']);
    expect(grantPurchase(s, SKIN_STARS_ID)).toBe(true);
    expect(ownedSkins(s)).toEqual(['classic', 'stars']);
    expect(s.stars).toBe(before.stars);
    expect(grantPurchase(s, 'nope')).toBe(false);
  });

  it('honours the retired MVP pack receipt as remove-ads only', () => {
    const s = defaultSave();
    const stars = s.stars;
    expect(grantPurchase(s, LEGACY_NO_ADS_PACK_ID)).toBe(true);
    expect(s.ads.removed).toBe(true);
    expect(s.stars).toBe(stars);
    expect(s.boosters.remix).toBe(1);
  });

  it('mock purchase flow: cancel, buy, already owned, restore; retired products cannot be bought', async () => {
    const st = memoryStorage();
    let approve = false;
    const iap = new MockPurchaseProvider(st, async () => approve);
    expect((await iap.purchase(REMOVE_ADS_ID)).error).toBe('cancelled');
    approve = true;
    expect((await iap.purchase(REMOVE_ADS_ID)).ok).toBe(true);
    expect((await iap.purchase(REMOVE_ADS_ID)).error).toBe('already_owned');
    expect((await iap.purchase(LEGACY_NO_ADS_PACK_ID)).error).toBe('unavailable');
    expect(await new MockPurchaseProvider(st, async () => false).restore()).toEqual([REMOVE_ADS_ID]);
  });
});
