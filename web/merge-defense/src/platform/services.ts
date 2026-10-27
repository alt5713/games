import { app } from '../app';
import { createAdProvider, readAdConfig } from './ads';
import { createPurchaseProvider, ownedIds } from './purchases';

const env = import.meta.env as unknown as Record<string, string | undefined>;

export const services = {
  ads: createAdProvider(readAdConfig(env)),
  iap: createPurchaseProvider(env.VITE_IAP_PROVIDER || 'mock', ownedIds(app.save.purchases)),
};

void services.ads.init();
void services.iap.init();
