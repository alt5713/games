import type { AdProvider, PurchaseProvider, PurchaseResult, RewardResult } from './types';
import { CATALOG } from './catalog';

/** Mock 광고: 화면에 'Mock 광고 자리'를 잠깐 보여 주고 보상을 준다. 외부 요청 없음. */
export class MockAdProvider implements AdProvider {
  readonly name = 'mock';
  constructor(private show: (ms: number) => Promise<void>, private waitMs = 1500) {}
  isAvailable(): boolean { return true; }
  async showRewarded(_placement: string): Promise<RewardResult> {
    await this.show(this.waitMs);
    return { rewarded: true };
  }
}

/** Mock 결제: 확인만 받고 이 기기에 '가짐'으로 기록. 실제 돈은 오가지 않는다. */
export class MockPurchaseProvider implements PurchaseProvider {
  readonly name = 'mock';
  constructor(private confirm: (productId: string) => Promise<boolean>) {}
  listProducts() { return CATALOG; }
  async purchase(productId: string): Promise<PurchaseResult> {
    if (!CATALOG.some((p) => p.id === productId)) return { ok: false, productId };
    return { ok: await this.confirm(productId), productId };
  }
}
