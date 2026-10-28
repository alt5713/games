/**
 * 인앱 결제 추상화. 판매 상품은 일회성 '광고 제거 + 부스터 팩' 하나뿐 (구독·가챠 없음).
 * 가격은 예시 데이터이며 실제 가격은 스토어 콘솔에서 정한다.
 */
import type { BoosterKind } from '../core/engine';
import type { Lang, StringKey } from '../core/i18n';
import type { SaveData, StorageLike } from '../core/save';

export interface ProductGrant {
  removeAds: boolean;
  boostersEach: number;
  stars: number;
}

export interface Product {
  id: string;
  titleKey: StringKey;
  descKey: StringKey;
  /** 예시 가격 */
  samplePrice: { KRW: number; USD: number };
  grant: ProductGrant;
  consumable: false;
}

export const NO_ADS_PACK_ID = 'starroad.beatconveyor.noads_pack';

export const PRODUCTS: Product[] = [
  {
    id: NO_ADS_PACK_ID,
    titleKey: 'shop.removeAds.title',
    descKey: 'shop.removeAds.desc',
    samplePrice: { KRW: 4400, USD: 2.99 },
    grant: { removeAds: true, boostersEach: 5, stars: 300 },
    consumable: false,
  },
];

export const PRODUCT_IDS: readonly string[] = PRODUCTS.map((p) => p.id);
export const REMOVE_ADS_PRODUCT_IDS: readonly string[] = PRODUCTS.filter((p) => p.grant.removeAds).map((p) => p.id);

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

/** 구매 보상을 save 에 반영 (같은 상품은 한 번만). 새로 지급했으면 true. */
export function grantPurchase(save: SaveData, productId: string): boolean {
  if (save.purchases.includes(productId)) return false;
  const p = PRODUCTS.find((x) => x.id === productId);
  if (!p) return false;
  save.purchases = [...save.purchases, productId];
  if (p.grant.removeAds) save.ads.removed = true;
  for (const k of Object.keys(save.boosters) as BoosterKind[]) save.boosters[k] += p.grant.boostersEach;
  save.stars += p.grant.stars;
  return true;
}

export const MOCK_RECEIPTS_KEY = 'starroad.beatConveyor.mockReceipts';

/** 결제 확인 화면 (Mock). 사용자가 승인하면 true. */
export type MockPurchasePresenter = (product: Product) => Promise<boolean>;

/** 예시 데이터용 Mock 결제. 영수증은 storage 에 저장되어 '구매 복원'을 흉내 낸다. */
export class MockPurchaseProvider implements PurchaseProvider {
  readonly name = 'mock';
  private storage: StorageLike | null;
  private presenter: MockPurchasePresenter;

  constructor(storage: StorageLike | null, presenter: MockPurchasePresenter) {
    this.storage = storage;
    this.presenter = presenter;
  }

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
