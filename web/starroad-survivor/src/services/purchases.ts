/**
 * 인앱 결제 추상화. 판매 상품은 일회성(비소모성) 두 개뿐이다: '광고 제거', '코스튬 팩'(외형만).
 * 구독·확률형(가챠)·능력치/재화 판매 없음 → 페이투윈 없음. 가격은 예시 데이터이며 실제 가격은 스토어 콘솔에서 정한다.
 */
import type { Lang, StringKey } from '../core/i18n';
import type { SaveData, StorageLike } from '../core/save';
import { COSTUME_PACK_ID, REMOVE_ADS_ID } from '../core/profile';

export interface Product {
  id: string;
  titleKey: StringKey;
  descKey: StringKey;
  /** 예시 가격 */
  samplePrice: { KRW: number; USD: number };
  kind: 'non_consumable';
  /** 게임 능력치에 영향이 있는가 (항상 false 여야 한다 — 테스트로 강제) */
  affectsStats: false;
}

export const PRODUCTS: Product[] = [
  { id: REMOVE_ADS_ID, titleKey: 'shop.removeAds.title', descKey: 'shop.removeAds.desc', samplePrice: { KRW: 3300, USD: 2.99 }, kind: 'non_consumable', affectsStats: false },
  { id: COSTUME_PACK_ID, titleKey: 'shop.costume.title', descKey: 'shop.costume.desc', samplePrice: { KRW: 2200, USD: 1.99 }, kind: 'non_consumable', affectsStats: false },
];

export function priceLabel(p: Product, lang: Lang): string {
  return lang === 'ko' ? `₩${p.samplePrice.KRW.toLocaleString('ko-KR')}` : `US$${p.samplePrice.USD.toFixed(2)}`;
}

export interface PurchaseResult {
  ok: boolean;
  productId: string;
  error?: 'cancelled' | 'failed' | 'unavailable' | 'already_owned';
}

export interface PurchaseProvider {
  readonly name: string;
  init(): Promise<void>;
  getProducts(): Promise<Product[]>;
  purchase(productId: string): Promise<PurchaseResult>;
  /** 이미 구매한 비소모성 상품 ID 목록 */
  restore(): Promise<string[]>;
}

/** 구매 권리를 save 에 반영 (같은 상품은 한 번만). 새로 반영했으면 true. */
export function grantPurchase(save: SaveData, productId: string): boolean {
  if (!PRODUCTS.some((p) => p.id === productId)) return false;
  if (save.purchases.includes(productId)) return false;
  save.purchases = [...save.purchases, productId];
  if (productId === REMOVE_ADS_ID) save.ads.removed = true;
  return true;
}

export const MOCK_RECEIPTS_KEY = 'starroad.survivor.mockReceipts';

/** 결제 확인 화면 (Mock). 사용자가 승인하면 true. */
export type MockPurchasePresenter = (product: Product) => Promise<boolean>;

/** 예시 데이터용 Mock 결제. 영수증은 storage 에 저장되어 '구매 복원'을 흉내 낸다. */
export class MockPurchaseProvider implements PurchaseProvider {
  readonly name = 'mock';

  constructor(
    private storage: StorageLike | null,
    private presenter: MockPurchasePresenter,
  ) {}

  async init(): Promise<void> {}

  async getProducts(): Promise<Product[]> {
    return PRODUCTS;
  }

  private receipts(): string[] {
    try {
      const raw = this.storage?.getItem(MOCK_RECEIPTS_KEY);
      const v = raw ? JSON.parse(raw) : [];
      return Array.isArray(v) ? v.filter((x) => typeof x === 'string') : [];
    } catch {
      return [];
    }
  }

  async purchase(productId: string): Promise<PurchaseResult> {
    const p = PRODUCTS.find((x) => x.id === productId);
    if (!p) return { ok: false, productId, error: 'unavailable' };
    if (this.receipts().includes(productId)) return { ok: false, productId, error: 'already_owned' };
    const approved = await this.presenter(p);
    if (!approved) return { ok: false, productId, error: 'cancelled' };
    try {
      this.storage?.setItem(MOCK_RECEIPTS_KEY, JSON.stringify([...this.receipts(), productId]));
    } catch {
      return { ok: false, productId, error: 'failed' };
    }
    return { ok: true, productId };
  }

  async restore(): Promise<string[]> {
    return this.receipts();
  }
}

export function createPurchaseProvider(provider: string, storage: StorageLike | null, presenter: MockPurchasePresenter): PurchaseProvider {
  if (provider !== 'mock') console.warn(`[iap] provider "${provider}" is not integrated yet; using mock`);
  // TODO(사람): 웹 결제(PG) 또는 TWA/Play Billing 연동 시 여기서 교체
  return new MockPurchaseProvider(storage, presenter);
}
