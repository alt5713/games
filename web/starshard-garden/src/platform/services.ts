/** Wires platform services from build-time env (VITE_* only; secrets never belong here). */
import { createAdProvider, readAdConfig, type AdProvider } from './ads';
import { createPurchaseProvider, type PurchaseProvider } from './purchases';

export interface Services {
  ads: AdProvider;
  purchases: PurchaseProvider;
}

export function createServices(env: Record<string, string | undefined> = import.meta.env as Record<string, string | undefined>): Services {
  return {
    ads: createAdProvider(readAdConfig(env)),
    purchases: createPurchaseProvider(env.VITE_IAP_PROVIDER),
  };
}
