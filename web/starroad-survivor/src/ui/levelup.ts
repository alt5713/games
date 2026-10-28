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
    case 'evolve': {
      const evo = WEAPONS[c.id].evolution!;
      return { name: t(lang, evo.nameKey), desc: t(lang, evo.descKey), icon: WEAPON_ICONS[c.id], lv: t(lang, 'levelup.evolve'), isNew: true };
    }
    case 'heal':
      return { name: t(lang, 'levelup.heal'), desc: t(lang, 'levelup.healDesc'), icon: PASSIVE_ICONS.vitality, lv: '', isNew: false };
    case 'shards':
      return { name: t(lang, 'levelup.shards'), desc: t(lang, 'levelup.shardsDesc'), icon: WEAPON_ICONS.bolt, lv: '', isNew: false };
  }
}

/** 모달이 뜬 직후 이 시간 동안은 카드를 누를 수 없다 (이동하던 손가락·연타로 원치 않는 카드가 골라지는 것 방지) */
export const LEVELUP_INPUT_DELAY_MS = 350;

export function levelUpModal(lang: Lang, w: World, onPick: (i: number) => void, onReroll: () => void): HTMLElement {
  let ready = false;
  const title: StringKey = w.choiceSource === 'chest' ? 'levelup.chest' : 'levelup.title';
  const cards = (w.choices ?? []).map((c, i) => {
    const x = choiceText(lang, c);
    return h(
      'button',
      { class: `card${c.type === 'evolve' ? ' evo' : ''}`, 'data-testid': `choice-${i}`, disabled: true, 'aria-keyshortcuts': String(i + 1), onclick: () => ready && onPick(i) },
      h('span', { class: 'ic', html: x.icon }),
      h('span', {},
        h('div', { class: 'nm' }, x.name, x.lv ? h('span', { class: `lv${x.isNew ? ' new' : ''}` }, x.isNew && c.type !== 'evolve' ? t(lang, 'levelup.new') : x.lv) : null),
        h('div', { class: 'ds' }, x.desc)),
    );
  });
  const reroll = w.rerollsLeft > 0 ? h('button', { class: 'btn', disabled: true, onclick: () => ready && onReroll(), 'data-testid': 'reroll' }, t(lang, 'levelup.reroll', { n: w.rerollsLeft })) : null;
  setTimeout(() => {
    ready = true;
    for (const c of cards) c.disabled = false;
    if (reroll) reroll.disabled = false;
  }, LEVELUP_INPUT_DELAY_MS);
  return h(
    'div',
    { class: 'modal', 'data-testid': 'levelup' },
    h('h2', {}, t(lang, title)),
    h('div', { class: 'cards' }, ...cards),
    reroll,
  );
}
