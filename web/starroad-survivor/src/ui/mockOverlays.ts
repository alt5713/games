/** Mock 광고·결제 화면 (예시 데이터). 실제 SDK 연동 시 사용하지 않는다. */
import { t, type Lang } from '../core/i18n';
import type { AdKind } from '../services/ads';
import { priceLabel, type Product } from '../services/purchases';
import { h } from './dom';

export const MOCK_AD_SECONDS = 2;

export function mockAdPresenter(root: HTMLElement, lang: () => Lang) {
  return (kind: AdKind) =>
    new Promise<boolean>((resolve) => {
      const L = lang();
      let left = MOCK_AD_SECONDS;
      const done = h('button', { class: 'btn primary wide', disabled: true, 'data-testid': 'ad-done' }, `${t(L, 'ad.done')} (${left})`);
      const skip = h('button', { class: 'btn wide', 'data-testid': 'ad-skip' }, t(L, 'ad.skip'));
      const el = h('div', { class: 'modal mock-ad', 'data-testid': 'mock-ad' },
        h('div', { class: 'ad-box' }, h('b', {}, 'StarRoad'), h('small', {}, t(L, 'common.sample'))),
        h('h2', {}, t(L, 'ad.title')),
        h('p', {}, t(L, 'ad.body')),
        kind === 'rewarded' ? done : null,
        kind === 'rewarded' ? skip : h('button', { class: 'btn primary wide', 'data-testid': 'ad-close' }, t(L, 'common.close')),
      );
      root.append(el);
      const finish = (v: boolean) => {
        clearInterval(timer);
        el.remove();
        resolve(v);
      };
      const timer = setInterval(() => {
        left--;
        done.textContent = left > 0 ? `${t(L, 'ad.done')} (${left})` : t(L, 'ad.done');
        if (left <= 0) {
          done.disabled = false;
          clearInterval(timer);
        }
      }, 1000);
      done.addEventListener('click', () => finish(true));
      skip.addEventListener('click', () => finish(false));
      el.querySelector('[data-testid=ad-close]')?.addEventListener('click', () => finish(true));
    });
}

export function mockPurchasePresenter(root: HTMLElement, lang: () => Lang) {
  return (p: Product) =>
    new Promise<boolean>((resolve) => {
      const L = lang();
      const el = h('div', { class: 'modal', 'data-testid': 'mock-iap' },
        h('h2', {}, t(L, 'iap.title')),
        h('p', {}, t(L, 'iap.body', { name: t(L, p.titleKey), price: priceLabel(p, L) })),
        h('button', { class: 'btn primary wide', 'data-testid': 'iap-confirm', onclick: () => { el.remove(); resolve(true); } }, t(L, 'iap.confirm')),
        h('button', { class: 'btn wide', 'data-testid': 'iap-cancel', onclick: () => { el.remove(); resolve(false); } }, t(L, 'common.cancel')),
      );
      root.append(el);
    });
}
