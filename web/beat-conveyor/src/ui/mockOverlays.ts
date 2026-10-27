import { t } from '../core/i18n';
import type { AdKind, AdPlacement } from '../services/ads';
import { priceLabel, type Product } from '../services/purchases';
import { getLang } from '../core/i18n';
import { h } from './dom';

/** Mock 광고 화면. 보상형은 3초 카운트다운 후 닫으면 보상, 그 전에 닫으면 보상 없음. */
export function presentMockAd(root: HTMLElement, kind: AdKind, placement: AdPlacement): Promise<boolean> {
  return new Promise((resolve) => {
    let left = kind === 'rewarded' ? 3 : 2;
    const counter = h('div', { class: 'muted' }, kind === 'rewarded' ? t('ad.rewardIn', { n: left }) : '');
    const close = h('button', { class: 'btn small', 'data-ad-close': '' }, t('ad.skip'));
    const el = h(
      'div',
      { class: 'ad-overlay', 'data-ad': kind, 'data-placement': placement },
      h('div', { class: 'pill' }, t('ad.label')),
      h('div', { class: 'ad-box' }, h('div', { style: 'font-size:3em' }, '📺'), t('ad.mockNotice'), h('code', {}, placement)),
      counter,
      close,
    );
    root.append(el);
    const timer = window.setInterval(() => {
      left--;
      counter.textContent = kind === 'rewarded' && left > 0 ? t('ad.rewardIn', { n: left }) : '';
      if (left <= 0) window.clearInterval(timer);
    }, 1000);
    close.addEventListener('click', () => {
      window.clearInterval(timer);
      el.remove();
      resolve(left <= 0 || kind === 'interstitial');
    });
  });
}

/** Mock 결제 확인 시트 */
export function presentMockPurchase(root: HTMLElement, p: Product): Promise<boolean> {
  return new Promise((resolve) => {
    const done = (v: boolean) => {
      el.remove();
      resolve(v);
    };
    const el = h(
      'div',
      { class: 'modal-bg', style: 'z-index:60' },
      h(
        'div',
        { class: 'modal', role: 'dialog', 'data-mock-purchase': p.id },
        h('div', { class: 'pill' }, 'Mock Store'),
        h('h3', {}, t(p.titleKey)),
        h('div', {}, t(p.descKey)),
        h('div', { class: 'reward' }, priceLabel(p, getLang())),
        h('div', { class: 'muted' }, t('shop.priceNote')),
        h('div', { class: 'row' }, h('button', { class: 'btn', onclick: () => done(false) }, t('common.cancel')), h('button', { class: 'btn primary', 'data-confirm-purchase': '', onclick: () => done(true) }, t('common.ok'))),
      ),
    );
    root.append(el);
  });
}
