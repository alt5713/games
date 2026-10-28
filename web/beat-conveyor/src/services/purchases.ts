/**
 * 인앱 결제 추상화 (Mock 유지). 판매 상품은 모두 일회성(비소모성)이며 게임 진행에 유리한 것은 팔지 않는다.
 *  - 광고 제거: 전면 광고만 제거 (보상형 광고는 원할 때만 보는 선택이므로 그대로)
 *  - 스킨 팩 2종: 음표 로봇 얼굴/장식만 바뀌는 순수 꾸미기 (색·탄수·판정에 영향 없음)
 * 구독·가챠(무작위 보상)·재화(별) 판매·부스터 판매 없음. 가격은 모두 '예시 데이터'이며 실제 가격은 스토어 콘솔에서 정한다.
 */
import type { Lang, StringKey } from '../core/i18n';
import type { SaveData, StorageLike } from '../core/save';

export type SkinId = 'classic' | 'shades' | 'stars';

export interface ProductGrant {
  removeAds: boolean;
  /** 해금되는 꾸미기 스킨 */
  skins: SkinId[];
}

export interface Product {
  id: string;
  kind: 'remove_ads' | 'skin_pack';
  titleKey: StringKey;
  descKey: StringKey;
  /** 예시 가격 */
  samplePrice: { KRW: number; USD: number };
  grant: ProductGrant;
  consumable: false;
}

export const REMOVE_ADS_ID = 'starroad.beatconveyor.remove_ads';
export const SKIN_SHADES_ID = 'starroad.beatconveyor.skin_shades';
export const SKIN_STARS_ID = 'starroad.beatconveyor.skin_stars';
/** MVP 의 '광고 제거 + 부스터 팩' (판매 중단). 이미 산 영수증은 광고 제거로만 인정 (부스터·별 추가 지급 없음) */
export const LEGACY_NO_ADS_PACK_ID = 'starroad.beatconveyor.noads_pack';

export const PRODUCTS: Product[] = [
  {
    id: REMOVE_ADS_ID,
    kind: 'remove_ads',
    titleKey: 'shop.removeAds.title',
    descKey: 'shop.removeAds.desc',
    samplePrice: { KRW: 3300, USD: 1.99 },
    grant: { removeAds: true, skins: [] },
    consumable: false,
  },
  {
    id: SKIN_SHADES_ID,
    kind: 'skin_pack',
    titleKey: 'shop.skin.shades.title',
    descKey: 'shop.skin.shades.desc',
    samplePrice: { KRW: 1200, USD: 0.99 },
    grant: { removeAds: false, skins: ['shades'] },
    consumable: false,
  },
  {
    id: SKIN_STARS_ID,
    kind: 'skin_pack',
    titleKey: 'shop.skin.stars.title',
    descKey: 'shop.skin.stars.desc',
    samplePrice: { KRW: 1200, USD: 0.99 },
    grant: { removeAds: false, skins: ['stars'] },
    consumable: false,
  },
];

const LEGACY_GRANTS: Record<string, ProductGrant> = { [LEGACY_NO_ADS_PACK_ID]: { removeAds: true, skins: [] } };

/** 저장 검증용: 판매 중 + 과거 상품 ID */
export const PRODUCT_IDS: readonly string[] = [...PRODUCTS.map((p) => p.id), ...Object.keys(LEGACY_GRANTS)];
export const REMOVE_ADS_PRODUCT_IDS: readonly string[] = [REMOVE_ADS_ID, LEGACY_NO_ADS_PACK_ID];

function grantOf(id: string): ProductGrant | null {
  return PRODUCTS.find((p) => p.id === id)?.grant ?? LEGACY_GRANTS[id] ?? null;
}

/** 저장의 영수증으로 해금된 스킨 (classic 은 기본) */
export function ownedSkins(save: SaveData): SkinId[] {
  const out: SkinId[] = ['classic'];
  for (const id of save.purchases) for (const s of grantOf(id)?.skins ?? []) if (!out.includes(s)) out.push(s);
  return out;
}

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

/** 구매 보상을 save 에 반영 (같은 상품은 한 번만). 새로 지급했으면 true. 재화·부스터는 절대 지급하지 않는다. */
export function grantPurchase(save: SaveData, productId: string): boolean {
  if (save.purchases.includes(productId)) return false;
  const g = grantOf(productId);
  if (!g) return false;
  save.purchases = [...save.purchases, productId];
  if (g.removeAds) save.ads.removed = true;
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
    // 판매 중인 상품만 살 수 있다 (과거 상품은 복원만)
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
    return this.receipts().filter((id) => PRODUCT_IDS.includes(id));
  }
}

export function createPurchaseProvider(provider: string, storage: StorageLike | null, presenter: MockPurchasePresenter): PurchaseProvider {
  if (provider !== 'mock') console.warn(`[iap] provider "${provider}" is not integrated yet; using mock`);
  // TODO(사람): 웹 결제(PG) 또는 TWA/Play Billing 연동 시 여기서 교체
  return new MockPurchaseProvider(storage, presenter);
}
