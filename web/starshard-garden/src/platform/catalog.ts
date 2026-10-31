/**
 * Product catalogue. Prices are EXAMPLE DATA (예시 데이터) for planning only.
 * Policy: one-time, non-consumable, cosmetic/convenience items only. No gacha, no
 * score multipliers, no piece selection, no subscriptions (enforced by tests).
 */
export type ProductId = 'ad_free' | 'supporter' | 'theme_dawn' | 'theme_aurora';
export type ProductKind = 'convenience' | 'cosmetic';

export interface Product {
  id: ProductId;
  kind: ProductKind;
  /** Example price in KRW. */
  priceKrw: number;
  nameKey: 'adFree' | 'supporter' | 'themeDawn' | 'themeAurora';
  descKey?: 'adFreeSub' | 'supporterSub';
  consumable: false;
}

export const CATALOG: readonly Product[] = [
  { id: 'ad_free', kind: 'convenience', priceKrw: 3900, nameKey: 'adFree', descKey: 'adFreeSub', consumable: false },
  { id: 'supporter', kind: 'cosmetic', priceKrw: 1900, nameKey: 'supporter', descKey: 'supporterSub', consumable: false },
  { id: 'theme_dawn', kind: 'cosmetic', priceKrw: 1500, nameKey: 'themeDawn', consumable: false },
  { id: 'theme_aurora', kind: 'cosmetic', priceKrw: 1500, nameKey: 'themeAurora', consumable: false },
];

export function formatKrw(n: number): string {
  return `₩${n.toLocaleString('ko-KR')}`;
}

export type RewardPlacement = 'continue' | 'hint' | 'theme_preview';

/** Rewarded-ad placements and what they grant (all optional, none in today's garden except theme preview). */
export const REWARDED: readonly { placement: RewardPlacement; perRound: number; dailyAllowed: boolean }[] = [
  { placement: 'continue', perRound: 1, dailyAllowed: false },
  { placement: 'hint', perRound: 3, dailyAllowed: false },
  { placement: 'theme_preview', perRound: 1, dailyAllowed: true },
];
