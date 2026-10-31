/** Purchase provider abstraction with a mock (no real payment). */
import { t } from '../core/i18n';
import { CATALOG, formatKrw, type Product, type ProductId } from './catalog';

export type PurchaseOutcome = 'purchased' | 'cancelled' | 'failed';

export interface PurchaseProvider {
  readonly name: string;
  getProducts(): Promise<readonly Product[]>;
  purchase(id: ProductId): Promise<PurchaseOutcome>;
  /** Product ids owned according to the store (for "restore purchases"). */
  restore(): Promise<ProductId[]>;
}

/** Mock store: confirms in an example panel; remembers owned items in memory. */
export class MockPurchaseProvider implements PurchaseProvider {
  readonly name = 'mock';
  autoOutcome: PurchaseOutcome | null = null;
  owned = new Set<ProductId>();

  async getProducts(): Promise<readonly Product[]> {
    return CATALOG;
  }

  purchase(id: ProductId): Promise<PurchaseOutcome> {
    const product = CATALOG.find((p) => p.id === id);
    if (!product) return Promise.resolve('failed');
    const finish = (o: PurchaseOutcome) => {
      if (o === 'purchased') this.owned.add(id);
      return o;
    };
    if (this.autoOutcome) return Promise.resolve(finish(this.autoOutcome));
    if (typeof document === 'undefined') return Promise.resolve(finish('purchased'));
    return new Promise((resolve) => {
      const wrap = document.createElement('div');
      wrap.className = 'ad-mock';
      wrap.setAttribute('role', 'dialog');
      wrap.setAttribute('data-testid', 'purchase-mock');
      const panel = document.createElement('div');
      panel.className = 'screen';
      const title = document.createElement('h2');
      title.textContent = `${t(product.nameKey)} · ${formatKrw(product.priceKrw)}`;
      const note = document.createElement('p');
      note.textContent = `${t('priceExample')} — mock`;
      const ok = document.createElement('button');
      ok.className = 'btn primary';
      ok.type = 'button';
      ok.dataset.testid = 'purchase-ok';
      ok.textContent = t('buy', { price: formatKrw(product.priceKrw) });
      const cancel = document.createElement('button');
      cancel.className = 'btn';
      cancel.type = 'button';
      cancel.textContent = t('close');
      panel.append(title, note, ok, cancel);
      wrap.append(panel);
      document.body.append(wrap);
      const done = (o: PurchaseOutcome) => {
        wrap.remove();
        resolve(finish(o));
      };
      ok.onclick = () => done('purchased');
      cancel.onclick = () => done('cancelled');
    });
  }

  async restore(): Promise<ProductId[]> {
    return [...this.owned];
  }
}

export function createPurchaseProvider(provider: string | undefined): PurchaseProvider {
  if (provider && provider !== 'mock') console.warn(`Purchase provider "${provider}" has no adapter in this build; using mock.`);
  return new MockPurchaseProvider();
}
