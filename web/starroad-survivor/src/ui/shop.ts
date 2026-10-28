/** 상점 탭: 일회성 상품 2종 + 구매 복원 */
import { t, type Lang } from '../core/i18n';
import type { SaveData } from '../core/save';
import { PRODUCTS, priceLabel } from '../services/purchases';
import { h } from './dom';

export function shopView(lang: Lang, save: SaveData, onBuy: (id: string) => void, onRestore: () => void): HTMLElement {
  const cards = PRODUCTS.map((p) => {
    const owned = save.purchases.includes(p.id);
    return h(
      'div',
      { class: 'product' },
      h('div', {}, h('b', {}, t(lang, p.titleKey)), h('small', {}, t(lang, p.descKey)), owned ? null : h('small', { class: 'sample' }, t(lang, 'shop.samplePrice'))),
      owned
        ? h('span', { class: 'maxed' }, t(lang, 'shop.owned'))
        : h('button', { class: 'btn primary', 'data-testid': `buy-${p.id.split('.').pop()}`, onclick: () => onBuy(p.id) },
            t(lang, 'shop.buy', { price: priceLabel(p, lang) })),
    );
  });
  return h(
    'div',
    { class: 'shop' },
    h('h3', {}, t(lang, 'shop.title'), h('span', { class: 'lvtag' }, t(lang, 'common.sample'))),
    ...cards,
    h('p', { class: 'muted small' }, t(lang, 'shop.note')),
    h('button', { class: 'btn wide', 'data-testid': 'restore', onclick: onRestore }, t(lang, 'shop.restore')),
  );
}
