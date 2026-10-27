import type { Lang } from '../core/i18n';

/** One-time (non-consumable) products only. No subscriptions, no random rewards. */
export type ProductId = 'remove_ads' | 'starter_pack';

export interface Product {
  id: ProductId;
  type: 'non_consumable';
  /** Example prices (예시 데이터) — real prices are set in the store console. */
  priceKRW: number;
  priceUSD: number;
}

export const PRODUCTS: Product[] = [
  { id: 'remove_ads', type: 'non_consumable', priceKRW: 3300, priceUSD: 2.99 },
  { id: 'starter_pack', type: 'non_consumable', priceKRW: 2200, priceUSD: 1.99 },
];

export function displayPrice(p: Product, lang: Lang): string {
  return lang === 'ko' ? `₩${p.priceKRW.toLocaleString('ko-KR')}` : `$${p.priceUSD.toFixed(2)}`;
}

export type PurchaseStatus = 'purchased' | 'already_owned' | 'cancelled' | 'failed';

export interface PurchaseResult {
  status: PurchaseStatus;
  productId: ProductId;
}

export interface PurchaseProvider {
  readonly name: string;
  init(): Promise<void>;
  getProducts(): Promise<Product[]>;
  purchase(id: ProductId): Promise<PurchaseResult>;
  /** Returns product ids the store says the player owns. */
  restore(): Promise<ProductId[]>;
}

export interface MockPurchaseOptions {
  owned?: ProductId[];
  /** Simulate the player cancelling the store sheet. */
  cancel?: boolean;
  delayMs?: number;
}

/** Example-data store: purchases succeed instantly, nothing is charged. */
export class MockPurchaseProvider implements PurchaseProvider {
  readonly name = 'mock';
  private owned: Set<ProductId>;

  constructor(private opts: MockPurchaseOptions = {}) {
    this.owned = new Set(opts.owned ?? []);
  }

  async init(): Promise<void> {}

  async getProducts(): Promise<Product[]> {
    return PRODUCTS.map((p) => ({ ...p }));
  }

  async purchase(id: ProductId): Promise<PurchaseResult> {
    if (!PRODUCTS.some((p) => p.id === id)) return { status: 'failed', productId: id };
    await new Promise((r) => setTimeout(r, this.opts.delayMs ?? 0));
    if (this.owned.has(id)) return { status: 'already_owned', productId: id };
    if (this.opts.cancel) return { status: 'cancelled', productId: id };
    this.owned.add(id);
    return { status: 'purchased', productId: id };
  }

  async restore(): Promise<ProductId[]> {
    return [...this.owned];
  }
}

export function createPurchaseProvider(provider: string, owned: ProductId[]): PurchaseProvider {
  if (provider !== 'mock') console.warn(`Purchase provider "${provider}" not available; using mock.`);
  return new MockPurchaseProvider({ owned, delayMs: 400 });
}

/** Map owned products onto save flags. Products are cosmetic/convenience only (no power). */
export function applyOwned(purchases: { removeAds: boolean; starterPack: boolean }, ids: ProductId[]): void {
  for (const id of ids) {
    if (id === 'remove_ads') purchases.removeAds = true;
    if (id === 'starter_pack') purchases.starterPack = true;
  }
}

export function ownedIds(purchases: { removeAds: boolean; starterPack: boolean }): ProductId[] {
  const out: ProductId[] = [];
  if (purchases.removeAds) out.push('remove_ads');
  if (purchases.starterPack) out.push('starter_pack');
  return out;
}
