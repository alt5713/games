import { INTERSTITIAL_EVERY, INTERSTITIAL_GRACE_RUNS } from './ads';
import { PRODUCTS, type ProductId } from './purchases';
import { MAX_DOUBLE_BONUS } from '../core/sim';

/**
 * Every way the game makes money, in one place (README table + policy tests).
 * Rules: no subscriptions, no paid randomness (gacha), nothing paid changes combat power.
 * Prices are example data only; real prices are set in the store console.
 */
export type MonetizationKind = 'rewarded_ad' | 'interstitial_ad' | 'one_time_purchase';

export interface MonetizationItem {
  id: string;
  kind: MonetizationKind;
  /** Example price in KRW/USD for purchases; 0 for ads. */
  priceKRW: number;
  priceUSD: number;
  /** Does it change combat strength? Purchases must be false. */
  affectsPower: boolean;
  /** Is the reward random? Must always be false. */
  randomReward: boolean;
  limit: string;
}

const price = (id: ProductId) => PRODUCTS.find((p) => p.id === id)!;

export const MONETIZATION: MonetizationItem[] = [
  { id: 'rewarded_double_bonus', kind: 'rewarded_ad', priceKRW: 0, priceUSD: 0, affectsPower: true, randomReward: false, limit: `opt-in, ${MAX_DOUBLE_BONUS}/run` },
  { id: 'rewarded_revive', kind: 'rewarded_ad', priceKRW: 0, priceUSD: 0, affectsPower: true, randomReward: false, limit: 'opt-in, 1/run' },
  { id: 'interstitial_run_end', kind: 'interstitial_ad', priceKRW: 0, priceUSD: 0, affectsPower: false, randomReward: false, limit: `after ${INTERSTITIAL_GRACE_RUNS} free runs, every ${INTERSTITIAL_EVERY} runs` },
  { id: 'remove_ads', kind: 'one_time_purchase', priceKRW: price('remove_ads').priceKRW, priceUSD: price('remove_ads').priceUSD, affectsPower: false, randomReward: false, limit: 'once' },
  { id: 'starter_pack', kind: 'one_time_purchase', priceKRW: price('starter_pack').priceKRW, priceUSD: price('starter_pack').priceUSD, affectsPower: false, randomReward: false, limit: 'once' },
];
