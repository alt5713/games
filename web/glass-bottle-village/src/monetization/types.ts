/** 수익화 인터페이스. 지금은 Mock 구현만 있다(실제 결제·광고 SDK 없음). */
export interface RewardResult { rewarded: boolean }

export interface AdProvider {
  readonly name: string;
  isAvailable(placement: string): boolean;
  showRewarded(placement: string): Promise<RewardResult>;
}

export interface Product {
  id: string;
  name: { ko: string; en: string };
  desc: { ko: string; en: string };
  /** 예시 가격(원) */
  priceKrw: number;
  kind: 'remove_ads' | 'cosmetic' | 'convenience' | 'supporter';
}

export interface PurchaseResult { ok: boolean; productId: string }

export interface PurchaseProvider {
  readonly name: string;
  listProducts(): Product[];
  purchase(productId: string): Promise<PurchaseResult>;
}
