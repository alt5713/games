import { describe, expect, it } from 'vitest';
import { MockAdProvider, UnavailableAdProvider, createAdProvider, readAdConfig, shouldShowInterstitial } from '../../src/services/ads';
import { MockPurchaseProvider, PRODUCTS, grantPurchase, priceLabel, MOCK_RECEIPTS_KEY } from '../../src/services/purchases';
import { MemoryStorage, defaultSave, sanitize } from '../../src/core/save';
import { COSTUME_PACK_ID, REMOVE_ADS_ID, setCostume } from '../../src/core/profile';
import { buildStats } from '../../src/core/build';

describe('광고', () => {
  it('env 에서 설정을 읽고, 비어 있으면 mock', () => {
    expect(readAdConfig({}).provider).toBe('mock');
    const c = readAdConfig({ VITE_AD_PROVIDER: ' admob ', VITE_AD_REWARDED_ID: 'ca-app-pub-x/y', VITE_AD_APP_ID: 'app' });
    expect(c).toEqual({ provider: 'admob', appId: 'app', rewardedId: 'ca-app-pub-x/y', interstitialId: '' });
  });
  it('mock 이 아닌 provider 는 아직 연동 전이라 광고 없음', () => {
    const p = createAdProvider(readAdConfig({ VITE_AD_PROVIDER: 'admob' }), async () => true);
    expect(p).toBeInstanceOf(UnavailableAdProvider);
    expect(p.isReady('rewarded')).toBe(false);
  });
  it('보상형: 끝까지 보면 rewarded, 닫으면 cancelled, 불가하면 unavailable', async () => {
    let answer = true;
    const ads = new MockAdProvider(async () => answer);
    expect(await ads.showRewarded('rewarded_revive')).toEqual({ shown: true, rewarded: true });
    answer = false;
    expect((await ads.showRewarded('rewarded_idle_double')).error).toBe('cancelled');
    ads.available = false;
    expect((await ads.showRewarded('rewarded_revive')).error).toBe('unavailable');
    expect(ads.log.map((l) => l.completed)).toEqual([true, false]);
  });
  it('전면 광고 정책: 처음 2판 없음, 이후 3판마다, 광고 제거 시 없음', () => {
    expect(shouldShowInterstitial(false, 1, 5)).toBe(false);
    expect(shouldShowInterstitial(false, 3, 2)).toBe(false);
    expect(shouldShowInterstitial(false, 3, 3)).toBe(true);
    expect(shouldShowInterstitial(true, 30, 30)).toBe(false);
  });
});

describe('결제', () => {
  it('상품은 일회성 2종뿐, 능력치에 영향 없음, 구독/가챠 없음', () => {
    expect(PRODUCTS.map((p) => p.id).sort()).toEqual([COSTUME_PACK_ID, REMOVE_ADS_ID].sort());
    for (const p of PRODUCTS) {
      expect(p.kind).toBe('non_consumable');
      expect(p.affectsStats).toBe(false);
      expect(p.id).not.toMatch(/sub|gacha|box|random|gem|shard/i);
    }
  });
  it('구매 반영은 한 번만, 광고 제거는 ads.removed, 코스튬 팩은 코스튬 선택만 열어 준다', () => {
    const s = defaultSave(0);
    const before = buildStats('lumi', s.meta);
    expect(grantPurchase(s, REMOVE_ADS_ID)).toBe(true);
    expect(grantPurchase(s, REMOVE_ADS_ID)).toBe(false);
    expect(s.ads.removed).toBe(true);
    expect(setCostume(s, 'bibi', 1)).toBe(false);
    expect(grantPurchase(s, COSTUME_PACK_ID)).toBe(true);
    expect(setCostume(s, 'bibi', 1)).toBe(true);
    expect(s.shards).toBe(0);
    expect(buildStats('lumi', s.meta)).toEqual(before);
    expect(grantPurchase(s, 'unknown')).toBe(false);
    // 저장/검증 후에도 코스튬 유지
    expect(sanitize(JSON.parse(JSON.stringify(s)), 0).costume.bibi).toBe(1);
  });
  it('Mock 결제: 승인/취소/이미 보유/복원', async () => {
    const st = new MemoryStorage();
    let approve = false;
    const iap = new MockPurchaseProvider(st, async () => approve);
    expect((await iap.purchase(REMOVE_ADS_ID)).error).toBe('cancelled');
    approve = true;
    expect((await iap.purchase(REMOVE_ADS_ID)).ok).toBe(true);
    expect((await iap.purchase(REMOVE_ADS_ID)).error).toBe('already_owned');
    expect((await iap.purchase('nope')).error).toBe('unavailable');
    expect(await new MockPurchaseProvider(st, async () => false).restore()).toEqual([REMOVE_ADS_ID]);
    st.setItem(MOCK_RECEIPTS_KEY, 'garbage');
    expect(await iap.restore()).toEqual([]);
  });
  it('가격 표기는 예시 데이터 (원/달러)', () => {
    expect(priceLabel(PRODUCTS[0], 'ko')).toMatch(/^₩[\d,]+$/);
    expect(priceLabel(PRODUCTS[0], 'en')).toMatch(/^US\$\d+\.\d\d$/);
  });
});

describe('수익화 정리 (폴리싱 P7)', () => {
  it('결과 2배는 런당 1회, 보상 0 이면 없음', async () => {
    const { doubleResult } = await import('../../src/core/rewards');
    const st = { doubled: false };
    const r = { kills: 10, time: 10, bosses: 0, clear: 0, bonus: 0, subtotal: 20, total: 20 };
    expect(doubleResult(st, r)).toBe(20);
    expect(doubleResult(st, r)).toBe(0);
    expect(doubleResult({ doubled: false }, { ...r, total: 0 })).toBe(0);
  });

  it('보상형 광고 지점은 부활·결과 2배·연습실 2배 (모두 선택형)', async () => {
    const { REWARDED_PLACEMENTS } = await import('../../src/services/ads');
    expect(REWARDED_PLACEMENTS.sort()).toEqual(['rewarded_idle_double', 'rewarded_results_double', 'rewarded_revive']);
  });

  it('상품 종류: 구독·확률형·재화/능력치 판매 없음 (코드 전체 검사)', async () => {
    const { readFileSync, readdirSync, statSync } = await import('node:fs');
    const { join } = await import('node:path');
    const root = new URL('../../src/', import.meta.url).pathname;
    const files: string[] = [];
    const walk = (d: string) => readdirSync(d).forEach((n) => (statSync(join(d, n)).isDirectory() ? walk(join(d, n)) : files.push(join(d, n))));
    walk(root);
    for (const f of files.filter((x) => /services\/|ui\/shop/.test(x))) {
      const code = readFileSync(f, 'utf8').replace(/\/\*[\s\S]*?\*\/|\/\/.*$/gm, '');
      expect(code, f).not.toMatch(/subscription|subscribe|gacha|lootbox|loot_box|kind: 'consumable/i);
    }
    expect(PRODUCTS.every((p) => p.samplePrice.KRW > 0 && p.samplePrice.USD > 0)).toBe(true);
  });
});
