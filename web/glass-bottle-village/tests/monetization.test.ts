import { describe, it, expect } from 'vitest';
import { CATALOG, FEATURE_FLAGS } from '../src/monetization/catalog';
import { MockAdProvider, MockPurchaseProvider } from '../src/monetization/mock';

describe('수익화 Mock', () => {
  it('상점 예시 목록과 가격', () => {
    const price = Object.fromEntries(CATALOG.map((p) => [p.id, p.priceKrw]));
    expect(price).toEqual({
      remove_ads: 5900, bottle_gourd: 2500, bottle_lamp: 2900, window_rainy: 1500, window_snowy: 1500,
      cork_set: 1200, light_pack: 2200, second_shelf: 3300, storage_plus: 1500, photo_pack: 1200, supporter: 9900,
    });
  });
  it('빨리 자라기 보상형 광고는 기본 꺼짐', () => {
    expect(FEATURE_FLAGS.rewardedFastGrow).toBe(false);
    expect(FEATURE_FLAGS.rewardedSeedBag).toBe(true);
  });
  it('Mock 광고는 보상을 주고, Mock 결제는 확인 결과를 따른다', async () => {
    const ad = new MockAdProvider(async () => {}, 0);
    expect(await ad.showRewarded('seed_bag')).toEqual({ rewarded: true });
    const yes = new MockPurchaseProvider(async () => true);
    const no = new MockPurchaseProvider(async () => false);
    expect(await yes.purchase('cork_set')).toEqual({ ok: true, productId: 'cork_set' });
    expect(await no.purchase('cork_set')).toEqual({ ok: false, productId: 'cork_set' });
    expect(await yes.purchase('gacha')).toEqual({ ok: false, productId: 'gacha' });
  });
});
