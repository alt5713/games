import { describe, expect, it } from 'vitest';
import { createAdProvider, MockAdProvider, readAdConfig, shouldShowInterstitial } from '../src/platform/ads';
import { applyOwned, displayPrice, MockPurchaseProvider, ownedIds, PRODUCTS } from '../src/platform/purchases';

describe('ads', () => {
  it('reads VITE_AD_* config with mock default', () => {
    expect(readAdConfig({}).provider).toBe('mock');
    const c = readAdConfig({ VITE_AD_PROVIDER: 'x', VITE_AD_REWARDED_ID: 'r1', VITE_AD_INTERSTITIAL_ID: 'i1', VITE_AD_APP_ID: 'a' });
    expect(c).toEqual({ provider: 'x', appId: 'a', rewardedId: 'r1', interstitialId: 'i1' });
  });

  it('mock rewarded ads reward after init', async () => {
    const ads = new MockAdProvider();
    expect((await ads.showRewarded('rewarded_revive')).status).toBe('failed');
    await ads.init();
    expect(ads.isRewardedReady()).toBe(true);
    expect((await ads.showRewarded('rewarded_double_bonus')).status).toBe('rewarded');
    expect((await ads.showInterstitial('interstitial_run_end')).status).toBe('shown');
    expect(ads.log.length).toBe(3);
  });

  it('mock handles no-fill and skip', async () => {
    const nofill = new MockAdProvider({ fillRate: 0.5, random: () => 0.9 });
    await nofill.init();
    expect((await nofill.showRewarded('rewarded_revive')).status).toBe('no_fill');
    const skip = new MockAdProvider({ skip: true });
    await skip.init();
    expect((await skip.showRewarded('rewarded_revive')).status).toBe('skipped');
  });

  it('unknown providers fall back to mock', () => {
    const orig = console.warn;
    console.warn = () => {};
    expect(createAdProvider({ provider: 'nope', appId: '', rewardedId: '', interstitialId: '' }).name).toBe('mock');
    console.warn = orig;
  });

  it('interstitial policy respects grace period, cadence and remove-ads', () => {
    expect(shouldShowInterstitial({ removeAds: false, runs: 1, adCounter: 5 })).toBe(false);
    expect(shouldShowInterstitial({ removeAds: false, runs: 5, adCounter: 2 })).toBe(false);
    expect(shouldShowInterstitial({ removeAds: false, runs: 5, adCounter: 3 })).toBe(true);
    expect(shouldShowInterstitial({ removeAds: true, runs: 5, adCounter: 9 })).toBe(false);
  });
});

describe('purchases', () => {
  it('only one-time products with example prices', () => {
    expect(PRODUCTS.map((p) => p.id).sort()).toEqual(['remove_ads', 'starter_pack']);
    for (const p of PRODUCTS) expect(p.type).toBe('non_consumable');
    expect(displayPrice(PRODUCTS[0], 'ko')).toBe('₩3,300');
    expect(displayPrice(PRODUCTS[0], 'en')).toBe('$2.99');
  });

  it('mock purchase, duplicate, cancel and restore', async () => {
    const iap = new MockPurchaseProvider();
    expect((await iap.purchase('remove_ads')).status).toBe('purchased');
    expect((await iap.purchase('remove_ads')).status).toBe('already_owned');
    expect(await iap.restore()).toEqual(['remove_ads']);
    const c = new MockPurchaseProvider({ cancel: true });
    expect((await c.purchase('starter_pack')).status).toBe('cancelled');
  });

  it('maps owned products to save flags and back', () => {
    const p = { removeAds: false, starterPack: false };
    applyOwned(p, ['starter_pack']);
    expect(p).toEqual({ removeAds: false, starterPack: true });
    expect(ownedIds(p)).toEqual(['starter_pack']);
  });
});
