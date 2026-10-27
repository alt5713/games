/** 레벨업 선택 모달 */
import type { World } from '../core/world';
import type { Choice } from '../core/levelup';
import { t, type Lang, type StringKey } from '../core/i18n';
import { WEAPONS } from '../data/weapons';
import { PASSIVES } from '../data/passives';
import { h } from './dom';
import { PASSIVE_ICONS, WEAPON_ICONS } from './icons';

export function choiceText(lang: Lang, c: Choice): { name: string; desc: string; icon: string; lv: string; isNew: boolean } {
  switch (c.type) {
    case 'weapon': {
      const d = WEAPONS[c.id];
      return { name: t(lang, d.nameKey), desc: t(lang, c.level === 1 ? d.descKey : 'weapon.up'), icon: WEAPON_ICONS[c.id], lv: `Lv.${c.level}`, isNew: c.level === 1 };
    }
    case 'passive': {
      const d = PASSIVES[c.id];
      return { name: t(lang, d.nameKey), desc: t(lang, d.descKey), icon: PASSIVE_ICONS[c.id], lv: `Lv.${c.level}`, isNew: c.level === 1 };
    }
    case 'heal':
      return { name: t(lang, 'levelup.heal'), desc: t(lang, 'levelup.healDesc'), icon: PASSIVE_ICONS.vitality, lv: '', isNew: false };
    case 'shards':
      return { name: t(lang, 'levelup.shards'), desc: t(lang, 'levelup.shardsDesc'), icon: WEAPON_ICONS.bolt, lv: '', isNew: false };
  }
}

export function levelUpModal(lang: Lang, w: World, onPick: (i: number) => void, onReroll: () => void): HTMLElement {
  const title: StringKey = w.choiceSource === 'chest' ? 'levelup.chest' : 'levelup.title';
  const cards = (w.choices ?? []).map((c, i) => {
    const x = choiceText(lang, c);
    return h(
      'button',
      { class: 'card', 'data-testid': `choice-${i}`, onclick: () => onPick(i) },
      h('span', { class: 'ic', html: x.icon }),
      h('span', {},
        h('div', { class: 'nm' }, x.name, x.lv ? h('span', { class: `lv${x.isNew ? ' new' : ''}` }, x.isNew ? t(lang, 'levelup.new') : x.lv) : null),
        h('div', { class: 'ds' }, x.desc)),
    );
  });
  return h(
    'div',
    { class: 'modal', 'data-testid': 'levelup' },
    h('h2', {}, t(lang, title)),
    h('div', { class: 'cards' }, ...cards),
    w.rerollsLeft > 0 ? h('button', { class: 'btn', onclick: onReroll, 'data-testid': 'reroll' }, t(lang, 'levelup.reroll', { n: w.rerollsLeft })) : null,
  );
}
